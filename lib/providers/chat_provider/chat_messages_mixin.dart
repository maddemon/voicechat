import 'dart:async';
import 'dart:developer' as dev;

import '../../config/model_registry.dart';
import '../../data/repositories/chat_repository/chat_stream.dart';
import '../../domain/models/chat.dart';
import '../../domain/models/message.dart';
import '../../domain/models/project.dart';
import '../../domain/models/settings.dart';
import '../../providers/tts_provider.dart';
import '../../utils/error_handler.dart';
import '../chat_provider.dart' show ChatState;
import 'chat_streaming_mixin.dart';

mixin ChatMessagesMixin on ChatStreamingMixin {
  @override
  List<ChatMessage> get messages;
  @override
  set messages(List<ChatMessage> value);

  @override
  ChatState get state;
  @override
  set state(ChatState value);

  @override
  String get errorMessage;
  @override
  set errorMessage(String value);

  @override
  String get lastGeneratedTitle;
  @override
  set lastGeneratedTitle(String value);

  Chat? get currentChat;
  set currentChat(Chat? value);

  List<Chat> get chats;
  set chats(List<Chat> value);

  @override
  void notify();

  TtsProvider? get ttsProvider;

  void _handleError(Object e, StackTrace stackTrace) {
    errorMessage = ErrorHandler.handleError(e, stackTrace);
    state = ChatState.error;
    notify();
  }

  void _moveChatToTop(String chatId) {
    final index = chats.indexWhere((c) => c.id == chatId);
    if (index <= 0) return;
    final chat = chats[index].copyWith(updatedAt: DateTime.now());
    final updatedChats = List<Chat>.from(chats);
    updatedChats.removeAt(index);
    updatedChats.insert(0, chat);
    chats = updatedChats;
    if (currentChat?.id == chatId) {
      currentChat = chat;
    }
    notify();
  }

  Future<void> loadChats(String? projectId) async {
    try {
      chats = await repository.getChats(projectId);
      notify();
    } catch (e, stackTrace) {
      _handleError(e, stackTrace);
    }
  }

  Future<List<Chat>> searchChats(String projectId, String query) async {
    try {
      return await repository.searchChats(projectId, query);
    } catch (e, stackTrace) {
      _handleError(e, stackTrace);
      return [];
    }
  }

  Future<Chat> createChat({String? projectId}) async {
    final chat = await repository.createChat(projectId: projectId);
    chats.insert(0, chat);
    currentChat = chat;
    messages = [];
    state = ChatState.idle;
    notify();
    return chat;
  }

  Future<void> switchChat(Chat chat) async {
    if (currentChat?.id == chat.id) return;

    ttsProvider?.stop();

    final wasActivelyStreaming =
        isStreamActive && activeStreamingChatId == currentChat?.id;

    if (wasActivelyStreaming) {
      freezeWithoutNotify();
      notify();
    }

    currentChat = chat;

    if (isChatStreaming(chat.id)) {
      state = ChatState.loading;
      notify();
      final history = await repository.getHistory(chat.id);
      messages = history;
      restoreStreamingState(chat.id);
      return;
    }

    removeStreamingState(chat.id);
    currentStreamingContent = '';
    currentStreamingReasoning = '';

    await loadMessages();
  }

  Future<void> deleteChat(String chatId) async {
    await repository.deleteChat(chatId);
    chats.removeWhere((c) => c.id == chatId);
    removeStreamingState(chatId);
    if (currentChat?.id == chatId) {
      currentChat = null;
      messages = [];
    }
    notify();
  }

  void clearCurrentChat() {
    if (isStreamActive && activeStreamingChatId == currentChat?.id) {
      freezeWithoutNotify();
    }
    ttsProvider?.stop();
    currentChat = null;
    messages = [];
    notify();
  }

  Future<void> loadMessages() async {
    if (currentChat == null) return;
    state = ChatState.loading;
    notify();

    try {
      messages = await repository.getHistory(currentChat!.id);
      state = ChatState.idle;

      if (maxContextTokens == 0) {
        setMaxContextTokens(ModelRegistry.get('').maxContextTokens);
      }

      final lastAssistant =
          messages.where((m) => m.role == MessageRole.assistant).lastOrNull;
      if (lastAssistant != null && lastAssistant.promptTokens > 0) {
        setUsageTokensFromHistory(
          promptTokens: lastAssistant.promptTokens,
          completionTokens: lastAssistant.completionTokens,
          cachedTokens: lastAssistant.cachedTokens,
          totalPromptTokens: lastAssistant.totalPromptTokens,
        );
      } else {
        resetUsageTokens();
      }
    } catch (e, stackTrace) {
      errorMessage = ErrorHandler.handleError(e, stackTrace);
      state = ChatState.error;
    }

    notify();
  }

  Future<void> sendMessage({
    required Project project,
    required String content,
    String? audioPath,
    bool deepThinkingEnabled = false,
    AppSettings? settings,
    String? focusDocument,
  }) async {
    if (content.trim().isEmpty && audioPath == null) return;
    if (currentChat == null) return;

    dev.log(
        '[ChatProvider] sendMessage called with model: ${settings?.model}, deepThinking: $deepThinkingEnabled',
        name: 'Debug');

    final chatId = currentChat!.id;

    setActiveStreamingChatId(chatId);

    final model = settings?.model ?? project.model;
    final modelInfo = ModelRegistry.get(model);
    setMaxContextTokens(modelInfo.maxContextTokens);
    resetUsageTokens();

    final userMessage = await repository.saveUserMessage(
      chatId: chatId,
      content: content.trim(),
      audioPath: audioPath,
    );

    unawaited(repository.touchUpdatedAt(chatId));
    _moveChatToTop(chatId);

    final isFirstMessage = messages.isEmpty;
    messages.add(userMessage);
    state = ChatState.streaming;
    currentStreamingContent = '';
    currentStreamingReasoning = '';
    lastGeneratedTitle = '';
    resetThinkTag();
    notify();

    try {
      final history = messages.where((m) => m.id != userMessage.id).toList();

      dev.log(
          '[ChatProvider] Calling repository with model: ${settings?.model}, project.model: ${project.model}',
          name: 'Debug');

      final stream = repository.chatStreamWithTools(
        project: project,
        history: history,
        userMessage: content.trim(),
        chatSummary: currentChat?.summary,
        projectSummary: project.summary,
        deepThinkingEnabled: deepThinkingEnabled,
        defaultModel: settings?.model,
        focusDocument: focusDocument,
        contextInjectionEnabled: settings?.contextInjectionEnabled ?? true,
        currentChatId: currentChat?.id,
      );

      streamSubscription = stream.listen(
        (event) {
          switch (event) {
            case ChatTextEvent(:final token, :final isReasoning):
              if (isReasoning) {
                writeReasoningToBuffer(token);
              } else {
                writeTokenToBuffer(token);
              }
            case ChatUsageEvent(
                :final promptTokens,
                :final completionTokens,
                :final totalTokens,
                :final cachedTokens,
              ):
              onUsageReceived(promptTokens, completionTokens, totalTokens,
                  cachedTokens: cachedTokens);
            case ChatToolCallsStartedEvent(:final toolCalls):
              onToolCallsStarted(toolCalls);
            case ChatToolCallCompletedEvent(
                :final toolCallId,
                :final summary,
                :final detail,
                :final documentChange,
                :final options,
              ):
              String? questionText;
              if (detail != null && detail.startsWith('已向用户提问：')) {
                questionText = detail.substring('已向用户提问：'.length);
              }
              onToolCallCompleted(toolCallId, summary,
                  detail: detail,
                  documentChange: documentChange,
                  questionText: questionText,
                  options: options);
          }
          startTypingAnimation();
        },
        onDone: () async {
          if (streamSubscription == null) return;
          final savedContent = fullStreamingContent;
          final savedCompletionTokens = completionTokens;
          final savedContextTokens = contextTokens;
          final savedCachedTokens = cachedTokens;
          final savedTotalPromptTokens = totalPromptTokens;
          await finalizeStreaming(isIncomplete: false);

          if (savedCompletionTokens > 0 || savedContextTokens > 0) {
            final lastAssistant = messages
                .where((m) => m.role == MessageRole.assistant)
                .lastOrNull;
            if (lastAssistant != null) {
              final idx = messages.indexWhere((m) => m.id == lastAssistant.id);
              if (idx >= 0) {
                messages[idx] = lastAssistant.copyWith(
                  completionTokens: savedCompletionTokens,
                  promptTokens: savedContextTokens,
                  cachedTokens: savedCachedTokens,
                  totalPromptTokens: savedTotalPromptTokens,
                );
              }
              await repository.updateMessageTokenUsage(
                messageId: lastAssistant.id,
                completionTokens: savedCompletionTokens,
                promptTokens: savedContextTokens,
                cachedTokens: savedCachedTokens,
                totalPromptTokens: savedTotalPromptTokens,
              );
              notify();
            }
          }

          if (isFirstMessage && savedContent.isNotEmpty) {
            final titleContext = '$content\n$savedContent';
            unawaited(
              repository.generateTitle(titleContext).then((title) {
                if (title.isNotEmpty) {
                  lastGeneratedTitle = title;
                  repository.updateChatTitle(chatId, title);
                  if (currentChat?.id == chatId) {
                    currentChat = currentChat!.copyWith(
                      title: title,
                      updatedAt: DateTime.now(),
                    );
                  }
                  notify();
                }
              }),
            );
          }

          unawaited(repository.updateChatSummary(chatId));
        },
        onError: (error, stackTrace) async {
          await finalizeStreaming(isIncomplete: true);
          if (currentChat?.id == chatId) {
            errorMessage = ErrorHandler.handleError(error, stackTrace);
            state = ChatState.error;
            notify();
          }
        },
      );
    } catch (e, stackTrace) {
      errorMessage = ErrorHandler.handleError(e, stackTrace);
      state = ChatState.error;
      notify();
    }
  }

  Future<void> sendAudioMessage({
    required Project project,
    required String audioPath,
    required String xunfeiAppId,
    required String xunfeiApiKey,
    required String xunfeiApiSecret,
    AppSettings? settings,
  }) async {
    repository.updateAsrCredentials(
      appId: xunfeiAppId,
      apiKey: xunfeiApiKey,
      apiSecret: xunfeiApiSecret,
    );

    state = ChatState.loading;
    errorMessage = '';
    notify();

    String content;
    try {
      content = await repository.transcribeAudio(audioPath);
    } catch (e, stackTrace) {
      errorMessage = ErrorHandler.handleError(e, stackTrace);
      state = ChatState.error;
      notify();
      return;
    }
    if (content.isEmpty) {
      errorMessage = '未能识别到语音内容，请重试';
      state = ChatState.error;
      notify();
      return;
    }
    final deepThinkingEnabled = settings?.deepThinkingEnabled ?? false;
    dev.log(
        '[ChatProvider] sendAudioMessage with model: ${settings?.model}, deepThinking: $deepThinkingEnabled',
        name: 'Debug');
    await sendMessage(
      project: project,
      content: content,
      audioPath: audioPath,
      deepThinkingEnabled: deepThinkingEnabled,
      settings: settings,
    );
  }
}
