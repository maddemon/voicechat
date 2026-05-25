import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:voicechat_app/config/app_config.dart';

import '../../data/repositories/chat_repository/chat_stream.dart';
import '../../data/repositories/project_repository.dart';
import '../../database/daos/provider_config_dao.dart';
import '../../domain/models/chat.dart';
import '../../domain/models/project.dart';
import '../../domain/models/sound_alert_type.dart';
import '../../domain/models/thinking_step.dart';
import '../../injection.dart';
import '../chat_provider.dart' show ChatProvider, ChatState;
import '../settings_provider.dart';
import '../sound_alert_provider.dart';
import '../tts_provider.dart';

class VoiceChatLlmHandler {
  ChatProvider? _chatProvider;
  TtsProvider? _ttsProvider;
  SettingsProvider? _settingsProvider;
  SoundAlertProvider? _soundAlertProvider;
  ProjectRepository? _projectRepository;

  StreamSubscription? _llmSubscription;

  StreamSubscription? get llmSubscription => _llmSubscription;

  void bind({
    required ChatProvider chatProvider,
    required TtsProvider ttsProvider,
    required SettingsProvider settingsProvider,
    required ProjectRepository projectRepository,
    SoundAlertProvider? soundAlertProvider,
  }) {
    _chatProvider = chatProvider;
    _ttsProvider = ttsProvider;
    _settingsProvider = settingsProvider;
    _soundAlertProvider = soundAlertProvider;
    _projectRepository = projectRepository;
  }

  void cancelLlmSubscription() {
    _llmSubscription?.cancel();
    _llmSubscription = null;
  }

  Future<void> processWithLlm({
    required String userText,
    required Future<void> Function() startVadListening,
    required void Function(ConversationMode, String) onModeChanged,
    required void Function() onLlmStreamComplete,
  }) async {
    if (userText.trim().isEmpty) {
      onModeChanged(ConversationMode.listening, '对话模式：监听中...');
      await startVadListening();
      return;
    }

    _ttsProvider?.stop();
    cancelLlmSubscription();
    if (_chatProvider != null) {
      await _chatProvider!.cancelStreaming();
    }

    onModeChanged(ConversationMode.processing, '对话模式：AI 思考中...');

    try {
      final chatProvider = _chatProvider;
      if (chatProvider == null) return;

      final model = _settingsProvider?.settings.model ?? '';
      if (model.isNotEmpty) {
        final dao = getIt<ProviderConfigDao>();
        final config = await dao.getByModelId(model);
        if (config != null) {
          chatProvider.updateApiKey(config.apiKey, baseUrl: config.baseUrl);
        }
      }

      if (chatProvider.currentChat == null) {
        debugPrint('[LlmHandler] 无法创建聊天，放弃本次请求');
        onModeChanged(ConversationMode.listening, '对话模式：监听中...');
        await startVadListening();
        return;
      }
      final currentChat = chatProvider.currentChat!;

      final repo = chatProvider.repository;
      final savedUserMessage = await repo.saveUserMessage(
        chatId: currentChat.id,
        content: userText,
      );

      _soundAlertProvider?.onSoundTrigger(SoundAlertType.sendSuccess);

      await chatProvider.loadMessages();

      final isFirstMessage = chatProvider.messages.length <= 1;

      final fullHistory = await repo.getHistory(currentChat.id);
      final history =
          fullHistory.where((m) => m.id != savedUserMessage.id).toList();
      final chat = await repo.getChat(currentChat.id);
      Project? project;
      if (chat?.projectId != null && _projectRepository != null) {
        project = await _projectRepository!.getById(chat!.projectId!);
      }

      final stream = repo.chatStreamWithTools(
        project: project ?? Project(id: '', name: '默认'),
        history: history,
        userMessage: userText,
        chatSummary: chat?.summary,
        projectSummary: project?.summary,
        deepThinkingEnabled:
            _settingsProvider?.settings.deepThinkingEnabled ?? false,
        defaultModel: _settingsProvider?.settings.model,
      );

      chatProvider.currentStreamingContent = '';
      chatProvider.currentStreamingReasoning = '';
      chatProvider.resetThinkTag();
      chatProvider.enableStreamingTts();
      chatProvider.state = ChatState.streaming;
      chatProvider.notify();

      await startVadListening();

      _llmSubscription = stream.listen(
        (event) {
          switch (event) {
            case ChatTextEvent(:final token, :final isReasoning):
              if (chatProvider.currentStreamingContent.isEmpty &&
                  chatProvider.currentStreamingReasoning.isEmpty) {
                _soundAlertProvider?.onSoundTrigger(SoundAlertType.llmStart);
              }
              if (isReasoning) {
                chatProvider.writeReasoningToBuffer(token);
              } else {
                chatProvider.processToken(token);
              }
              chatProvider.startTypingAnimation();
            case ChatUsageEvent(
                :final promptTokens,
                :final completionTokens,
                :final totalTokens,
                :final cachedTokens,
              ):
              chatProvider.onUsageReceived(
                  promptTokens, completionTokens, totalTokens,
                  cachedTokens: cachedTokens);
            case ChatToolCallsStartedEvent(:final toolCalls):
              chatProvider.onToolCallsStarted(toolCalls);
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
              chatProvider.onToolCallCompleted(toolCallId, summary,
                  detail: detail,
                  documentChange: documentChange,
                  questionText: questionText,
                  options: options);
          }
        },
        onDone: () {
          debugPrint('[LlmHandler] LLM stream onDone');
          chatProvider.cancelTypingAnimation();
          if (chatProvider.hasBufferedContent) {
            chatProvider.flushBuffers();
          }
          onLlmStreamComplete();
        },
        onError: (e) {
          debugPrint('LLM 流式错误: $e');
          chatProvider.cancelStreaming();
          onModeChanged(ConversationMode.listening, '对话模式：监听中...');
          startVadListening();
        },
      );

      if (isFirstMessage) {
        _generateChatTitle(currentChat.id, userText);
      }
    } catch (e) {
      debugPrint('LLM 请求失败: $e');
      onModeChanged(ConversationMode.listening, '对话模式：监听中...');
      await startVadListening();
    }
  }

  Future<void> _generateChatTitle(String chatId, String firstMessage) async {
    try {
      final chatProvider = _chatProvider;
      if (chatProvider == null) return;
      final title = await chatProvider.repository.generateTitle(firstMessage);
      await chatProvider.repository.updateChatTitle(chatId, title);
      final currentChat = chatProvider.currentChat;
      if (currentChat != null && currentChat.id == chatId) {
        chatProvider.currentChat = Chat(
          id: currentChat.id,
          projectId: currentChat.projectId,
          title: title,
          summary: currentChat.summary,
          createdAt: currentChat.createdAt,
          updatedAt: DateTime.now(),
        );
        chatProvider.notify();
      }
    } catch (e) {
      debugPrint('VAD模式下标题生成失败: $e');
    }
  }

  Future<void> onLlmStreamComplete({
    required void Function() onSwitchToTtsMode,
    required void Function(ConversationMode, String) onModeChanged,
    required Future<void> Function() startVadListening,
    required void Function() scheduleMemoryGeneration,
  }) async {
    debugPrint('[LlmHandler] onLlmStreamComplete 开始');
    final chatProvider = _chatProvider;
    if (chatProvider == null) {
      onModeChanged(ConversationMode.listening, '对话模式：监听中...');
      await startVadListening();
      return;
    }

    chatProvider.cancelTypingAnimation();
    if (chatProvider.hasBufferedContent) {
      chatProvider.flushBuffers();
    }

    final contentForTts = chatProvider.currentStreamingContent;
    final reasoning = chatProvider.currentStreamingReasoning;
    final savedCompletionTokens = chatProvider.completionTokens;
    final savedContextTokens = chatProvider.contextTokens;
    final savedCachedTokens = chatProvider.cachedTokens;
    final savedTotalPromptTokens = chatProvider.totalPromptTokens;
    final tSteps = chatProvider.thinkingSteps.map((s) {
      if (s is ReasoningStep && s.isStreaming) {
        return ReasoningStep(text: s.text, isStreaming: false);
      }
      return s;
    }).toList();

    debugPrint(
        '[LlmHandler] contentForTts长度=${contentForTts.length}, reasoning长度=${reasoning.length}, completionTokens=$savedCompletionTokens, promptTokens=$savedContextTokens');

    chatProvider.flushStreamingTtsRemainder();

    final hasContent = contentForTts.isNotEmpty || reasoning.isNotEmpty;
    if (hasContent) {
      final chat = chatProvider.currentChat;
      if (chat != null) {
        final fullContent = reasoning.isNotEmpty
            ? '${AppConfig.thinkTag}$reasoning${AppConfig.thinkEndTag}\n\n$contentForTts'
            : contentForTts;
        final cleanContent = reasoning.isNotEmpty ? contentForTts : fullContent;
        final reasoningContent = reasoning.isNotEmpty ? reasoning : null;

        final assistantMessage =
            await chatProvider.repository.saveAssistantMessage(
          chatId: chat.id,
          content: fullContent,
          thinkingSteps: tSteps,
        );

        if (savedCompletionTokens > 0 || savedContextTokens > 0) {
          await chatProvider.repository.updateMessageTokenUsage(
            messageId: assistantMessage.id,
            completionTokens: savedCompletionTokens,
            promptTokens: savedContextTokens,
            cachedTokens: savedCachedTokens,
            totalPromptTokens: savedTotalPromptTokens,
          );
        }

        final savedMessage = assistantMessage.copyWith(
          content: cleanContent,
          reasoningContent: reasoningContent,
          completionTokens: savedCompletionTokens,
          promptTokens: savedContextTokens,
          cachedTokens: savedCachedTokens,
          totalPromptTokens: savedTotalPromptTokens,
        );

        chatProvider.currentStreamingContent = '';
        chatProvider.currentStreamingReasoning = '';
        chatProvider.state = ChatState.idle;

        final idx =
            chatProvider.messages.indexWhere((m) => m.id == savedMessage.id);
        if (idx >= 0) {
          chatProvider.messages[idx] = savedMessage;
        } else {
          chatProvider.messages.add(savedMessage);
        }
        chatProvider.notify();
      }
    } else {
      chatProvider.currentStreamingContent = '';
      chatProvider.currentStreamingReasoning = '';
      chatProvider.state = ChatState.idle;
      chatProvider.notify();
    }

    if (contentForTts.isNotEmpty) {
      onSwitchToTtsMode();
      onModeChanged(ConversationMode.speaking, '对话模式：AI 回复中...');
    } else {
      debugPrint('[LlmHandler] 无TTS内容，直接回到listening');
      onModeChanged(ConversationMode.listening, '对话模式：监听中...');
    }

    scheduleMemoryGeneration();
  }
}

enum ConversationMode {
  idle,
  listening,
  recording,
  processing,
  speaking,
}
