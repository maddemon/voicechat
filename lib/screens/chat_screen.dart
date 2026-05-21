import 'dart:async';
import 'dart:developer' as dev;

import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:provider/provider.dart';

import '../domain/models/message.dart' as domain;
import '../providers/chat_provider.dart';
import '../providers/project_provider.dart';
import '../providers/recording_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/tts_provider.dart';
import '../providers/voice_chat_orchestrator.dart';
import '../providers/voice_chat_service_provider.dart';
import '../widgets/document_drawer.dart';
import 'chat/chat_app_bar.dart';
import 'chat/chat_composer.dart';
import 'chat/chat_message_list.dart';
import 'chat/chat_streaming_mixin.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with ChatStreamingMixin {
  @override
  late InMemoryChatController chatController;
  @override
  final ScrollController scrollController = ScrollController();
  final _currentUser = const User(id: 'user');
  final _agent = const User(id: 'agent');
  final TextEditingController textController = TextEditingController();
  final FocusNode focusNode = FocusNode();
  final GlobalKey composerKey = GlobalKey();
  @override
  bool isStreaming = false;
  @override
  ChatState previousState = ChatState.idle;
  bool isComposerMaximized = false;
  @override
  bool deepThinkingEnabled = false;

  // 流式响应占位消息 ID，用于在 ChatController 中显示中间内容
  @override
  String get streamingPlaceholderId => '_streaming_';

  @override
  void initState() {
    super.initState();
    chatController = InMemoryChatController();
    // 从设置中加载深度思考状态
    final settingsProvider = context.read<SettingsProvider>();
    deepThinkingEnabled = settingsProvider.settings.deepThinkingEnabled;
    dev.log(
        '[ChatScreen] initState - model: ${settingsProvider.settings.model}, deepThinking: $deepThinkingEnabled',
        name: 'Debug');
    initStreamListener();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chatProvider = context.read<ChatProvider>();
      final projectProvider = context.read<ProjectProvider>();
      chatProvider.loadChats(projectProvider.currentProject?.id);
      if (chatProvider.currentChat != null) {
        loadCurrentMessages();
      }
    });
  }

  @override
  VoidCallback get onLoadCurrentMessages => loadCurrentMessages;

  @override
  Function(ChatProvider) get onSpeakLastAssistantMessage =>
      _speakLastAssistantMessage;

  void loadCurrentMessages() {
    final chatProvider = context.read<ChatProvider>();

    // 如果正在 streaming，排除最后一条 assistant 消息（正在生成的）
    // 流式内容由 textMessageBuilder 直接通过 ChatProvider 获取并显示
    List<domain.ChatMessage> messagesToShow;
    if (isStreaming &&
        chatProvider.messages.isNotEmpty &&
        chatProvider.messages.last.role == domain.MessageRole.assistant) {
      messagesToShow =
          chatProvider.messages.take(chatProvider.messages.length - 1).toList();
    } else {
      messagesToShow = chatProvider.messages;
    }

    chatController.setMessages(
      messagesToShow.map(toChatUiMessage).toList(),
    );
    scrollToBottom();
  }

  TextMessage toChatUiMessage(domain.ChatMessage msg) {
    return TextMessage(
      id: msg.id,
      authorId:
          msg.role == domain.MessageRole.user ? _currentUser.id : _agent.id,
      createdAt: msg.timestamp.toUtc(),
      text: msg.content,
    );
  }

  void scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    final chatProvider = context.read<ChatProvider>();
    final projectProvider = context.read<ProjectProvider>();
    final settingsProvider = context.read<SettingsProvider>();

    if (!settingsProvider.hasApiKey) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在设置中配置 API Key')),
      );
      return;
    }

    chatProvider.updateApiKey(settingsProvider.apiKey);

    if (chatProvider.currentChat == null) {
      await chatProvider.createChat(
          projectId: projectProvider.currentProject?.id);
    }

    textController.clear();
    // 不直接插入消息到 chatController，由 loadCurrentMessages 统一加载
    // 避免消息重复（ChatProvider 也会将消息加入 _messages）

    try {
      final deepThinkingEnabled = settingsProvider.settings.deepThinkingEnabled;
      final model = settingsProvider.settings.model;
      dev.log(
          '[ChatScreen] Sending message with model: $model, deepThinking: $deepThinkingEnabled',
          name: 'Debug');
      await chatProvider.sendMessage(
        project: projectProvider.currentProject,
        content: text.trim(),
        deepThinkingEnabled: deepThinkingEnabled,
        settings: settingsProvider.settings,
        focusDocument: chatProvider.focusDocument,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('发送失败: $e')),
      );
    }
  }

  Future<void> _handleVoiceSend() async {
    final recordingProvider = context.read<RecordingProvider>();
    if (!recordingProvider.isRecording) return;

    final audioPath = await recordingProvider.stopRecording();
    if (audioPath == null || !mounted) return;

    final projectProvider = context.read<ProjectProvider>();
    final settingsProvider = context.read<SettingsProvider>();
    final chatProvider = context.read<ChatProvider>();

    if (!settingsProvider.hasApiKey) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在设置中配置 API Key')),
      );
      return;
    }

    chatProvider.updateApiKey(settingsProvider.apiKey);

    if (chatProvider.currentChat == null) {
      await chatProvider.createChat(
          projectId: projectProvider.currentProject?.id);
    }

    final pendingId = 'pending_voice_${DateTime.now().millisecondsSinceEpoch}';
    await chatController.insertMessage(
      TextMessage(
        id: pendingId,
        authorId: _currentUser.id,
        createdAt: DateTime.now().toUtc(),
        text: '🎙️ 语音识别中…',
      ),
    );
    scrollToBottom();

    String recognizedText;
    try {
      final vadAsrService = context.read<VoiceChatOrchestrator>().vadAsrService;
      if (!vadAsrService.isInitialized) {
        await vadAsrService.initialize();
      }
      recognizedText = await vadAsrService.recognizeFile(audioPath);
    } catch (e) {
      if (!mounted) return;
      final msgs = chatController.messages.toList();
      msgs.removeWhere((m) => m.id == pendingId);
      chatController.setMessages(msgs);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('语音识别失败: $e')),
      );
      return;
    }

    if (!mounted) return;

    if (recognizedText.trim().isEmpty) {
      final msgs = chatController.messages.toList();
      msgs.removeWhere((m) => m.id == pendingId);
      chatController.setMessages(msgs);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('未识别到语音内容')),
      );
      return;
    }

    chatController.updateMessage(
      chatController.messages.firstWhere((m) => m.id == pendingId),
      TextMessage(
        id: pendingId,
        authorId: _currentUser.id,
        createdAt: DateTime.now().toUtc(),
        text: recognizedText.trim(),
      ),
    );
    scrollToBottom();

    await sendMessage(recognizedText.trim());
  }

  void _speakLastAssistantMessage(ChatProvider provider) {
    if (provider.messages.isEmpty) return;
    final lastMsg = provider.messages.last;
    if (lastMsg.role != domain.MessageRole.assistant) return;
    if (lastMsg.content.isEmpty) return;

    final settings = context.read<SettingsProvider>();
    if (!settings.settings.ttsEnabled) return;

    context.read<TtsProvider>().speak(lastMsg.content);
  }

  Future<void> _handleNewChat() async {
    final chatProvider = context.read<ChatProvider>();
    final projectProvider = context.read<ProjectProvider>();

    // 如果当前已是空聊天，直接使用
    if (chatProvider.currentChat != null && chatProvider.messages.isEmpty) {
      return;
    }

    // 优先复用已有的未使用空聊天
    // 检查是否有其他未使用的空聊天
    for (final chat in chatProvider.chats) {
      if (chat.id != chatProvider.currentChat?.id) {
        final isEmpty = await chatProvider.isChatEmpty(chat.id);
        if (isEmpty) {
          await chatProvider.switchChat(chat);
          chatController.setMessages([]);
          focusNode.requestFocus();
          return;
        }
      }
    }

    // 没有空聊天才创建新的
    await chatProvider.createChat(
        projectId: projectProvider.currentProject?.id);
    chatController.setMessages([]);
  }

  /// 更新流式占位消息:确保 chatController 中始终只有一条流式占位消息
  /// 每次调用都会更新占位消息,触发 Chat widget 重建以显示最新流式内容
  @override
  void updateStreamingPlaceholder() {
    // 如果不在流式状态,不插入占位消息
    if (!isStreaming) return;

    final provider = context.read<ChatProvider>();
    final content = provider.currentStreamingContent;
    final reasoning = provider.currentStreamingReasoning;

    // 如果流式内容为空，不显示占位消息
    if (content.isEmpty && reasoning.isEmpty) return;

    // 检查是否已经有流式占位消息
    final existingIndex = chatController.messages
        .indexWhere((m) => m.id == streamingPlaceholderId);

    final placeholderMsg = TextMessage(
      id: streamingPlaceholderId,
      authorId: _agent.id,
      createdAt: DateTime.now().toUtc(),
      text: content, // 使用实际内容,触发 Chat widget 重建
    );

    if (existingIndex >= 0) {
      // 已存在:更新占位消息,触发 Chat widget 重建
      chatController.updateMessage(
        chatController.messages[existingIndex],
        placeholderMsg,
      );
    } else {
      // 不存在:插入新的占位消息
      chatController.insertMessage(placeholderMsg);
      scrollToBottom();
    }
  }

  /// 流式完成后移除占位消息
  @override
  void removeStreamingPlaceholder() {
    final existing =
        chatController.messages.whereType<TextMessage>().firstWhere(
              (m) => m.id == streamingPlaceholderId,
              orElse: () => TextMessage(
                id: '',
                authorId: '',
                createdAt: DateTime.now().toUtc(),
                text: '',
              ),
            );
    if (existing.id.isNotEmpty) {
      chatController.removeMessage(existing);
      dev.log('[ChatScreen] Removed streaming placeholder', name: 'Debug');
    } else {
      dev.log('[ChatScreen] No streaming placeholder to remove', name: 'Debug');
    }
  }

  @override
  void dispose() {
    disposeStreaming();
    chatController.dispose();
    textController.dispose();
    focusNode.dispose();
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final projectProvider = context.watch<ProjectProvider>();
    return GestureDetector(
      onTap: () {
        focusNode.unfocus();
      },
      behavior: HitTestBehavior.translucent,
      child: Scaffold(
        appBar: ChatAppBar(
          isStreaming: isStreaming,
          onStop: () => context.read<ChatProvider>().cancelStreaming(),
          onNewChat: _handleNewChat,
        ),
        endDrawer: projectProvider.currentProject != null
            ? DocumentDrawer(
                projectId: projectProvider.currentProject!.id,
              )
            : null,
        body: Column(
          children: [
            Expanded(
              child: ChatMessageList(
                chatController: chatController,
                scrollController: scrollController,
                currentUser: _currentUser,
                agent: _agent,
                isStreaming: isStreaming,
                streamingPlaceholderId: streamingPlaceholderId,
                onNewChat: _handleNewChat,
                onLoadCurrentMessages: loadCurrentMessages,
              ),
            ),
            ChatComposer(
              textController: textController,
              focusNode: focusNode,
              isStreaming: isStreaming,
              composorKey: composerKey,
              onMaximizeChanged: (maximized) {
                setState(() {
                  isComposerMaximized = maximized;
                });
              },
              onSend: (text) async => sendMessage(text),
              onStop: () => context.read<ChatProvider>().cancelStreaming(),
              onVoiceStart: () async {
                final orchestrator = context.read<VoiceChatOrchestrator>();
                final serviceProvider =
                    context.read<VoiceChatServiceProvider>();
                if (serviceProvider.isInConversationMode) {
                  await orchestrator.pauseVdaForVoiceKeyboard();
                }
                context.read<TtsProvider>().stop();
                context.read<RecordingProvider>().startRecording();
              },
              onVoiceEnd: () async {
                await _handleVoiceSend();
                final orchestrator = context.read<VoiceChatOrchestrator>();
                final serviceProvider =
                    context.read<VoiceChatServiceProvider>();
                if (serviceProvider.isInConversationMode) {
                  await orchestrator.resumeVdaForVoiceKeyboard();
                }
              },
              deepThinkingEnabled: deepThinkingEnabled,
              onDeepThinkingChanged: (value) async {
                final settingsProvider = context.read<SettingsProvider>();
                await settingsProvider.updateDeepThinkingEnabled(value);
                if (mounted) {
                  setState(() {
                    deepThinkingEnabled = value;
                  });
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
