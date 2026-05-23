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
import 'chat/chat_app_bar.dart';
import 'chat/chat_composer.dart';
import 'chat/chat_message_list.dart';
import 'chat/chat_streaming_mixin.dart';
import '../utils/scroll_utils.dart' as scroll_utils;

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
  ChatState previousState = ChatState.idle;
  @override
  String previousTitle = '';
  bool isComposerMaximized = false;
  @override
  bool deepThinkingEnabled = false;

  static const _streamingMessageId = '_streaming_';
  static const _pendingAudioMessageId = '_pending_audio_';

  @override
  String get streamingMessageId => _streamingMessageId;

  @override
  void initState() {
    super.initState();
    chatController = InMemoryChatController();
    final settingsProvider = context.read<SettingsProvider>();
    deepThinkingEnabled = settingsProvider.settings.deepThinkingEnabled;
    dev.log(
        '[ChatScreen] initState - model: ${settingsProvider.settings.model}, deepThinking: $deepThinkingEnabled',
        name: 'Debug');
    initStreamListener();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chatProvider = context.read<ChatProvider>();
      final projectProvider = context.read<ProjectProvider>();
      chatProvider.loadChats(projectProvider.currentProject.id);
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
    final isStreaming = chatProvider.state == ChatState.streaming;

    final uiMessages = chatProvider.messages.map(toChatUiMessage).toList();

    if (chatProvider.pendingAudioPath != null) {
      uiMessages.add(TextMessage(
        id: _pendingAudioMessageId,
        authorId: _currentUser.id,
        createdAt: DateTime.now().toUtc(),
        text: '🎙️ 语音识别中…',
      ));
    }

    if (isStreaming) {
      final hasStreamingMsg =
          uiMessages.any((m) => m.id == _streamingMessageId);
      if (!hasStreamingMsg) {
        uiMessages.add(TextMessage(
          id: _streamingMessageId,
          authorId: _agent.id,
          createdAt: DateTime.now().toUtc(),
          text: '',
        ));
      }
    }

    chatController.setMessages(uiMessages);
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

  void scrollToBottom() => scroll_utils.scrollToBottom(scrollController);

  bool _ensureApiKey() {
    final settingsProvider = context.read<SettingsProvider>();
    if (!settingsProvider.hasApiKey) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在设置中配置 API Key')),
      );
      return false;
    }
    context.read<ChatProvider>().updateApiKey(settingsProvider.apiKey);
    return true;
  }

  Future<void> sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    context.read<TtsProvider>().stop();

    final chatProvider = context.read<ChatProvider>();
    final projectProvider = context.read<ProjectProvider>();

    if (!_ensureApiKey()) return;

    if (chatProvider.currentChat == null) {
      await chatProvider.createChat(
          projectId: projectProvider.currentProject.id);
    }

    textController.clear();

    try {
      final settingsProvider = context.read<SettingsProvider>();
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

  static const _minPendingVisibleDuration = Duration(milliseconds: 600);

  Future<void> _handleVoiceSend() async {
    final recordingProvider = context.read<RecordingProvider>();
    if (!recordingProvider.isRecording) return;

    final audioPath = await recordingProvider.stopRecording();
    if (audioPath == null || !mounted) return;

    final projectProvider = context.read<ProjectProvider>();
    final chatProvider = context.read<ChatProvider>();

    if (!_ensureApiKey()) return;

    if (chatProvider.currentChat == null) {
      await chatProvider.createChat(
          projectId: projectProvider.currentProject.id);
    }

    chatProvider.setPendingAudioState(audioPath);
    loadCurrentMessages();

    final pendingStart = DateTime.now();

    String recognizedText;
    try {
      recognizedText =
          await context.read<VoiceChatOrchestrator>().recognizeFile(audioPath);
    } catch (e) {
      await _ensurePendingMinVisible(pendingStart);
      if (!mounted) return;
      chatProvider.clearPendingAudioState();
      loadCurrentMessages();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('语音识别失败: $e')),
      );
      return;
    }

    await _ensurePendingMinVisible(pendingStart);

    if (!mounted) return;

    if (recognizedText.trim().isEmpty) {
      chatProvider.clearPendingAudioState();
      loadCurrentMessages();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('未识别到语音内容')),
      );
      return;
    }

    chatProvider.clearPendingAudioState();
    await sendMessage(recognizedText.trim());
  }

  Future<void> _ensurePendingMinVisible(DateTime pendingStart) async {
    final elapsed = DateTime.now().difference(pendingStart);
    if (elapsed < _minPendingVisibleDuration) {
      await Future.delayed(_minPendingVisibleDuration - elapsed);
    }
  }

  void _speakLastAssistantMessage(ChatProvider provider) {}

  Future<void> _handleNewChat() async {
    final chatProvider = context.read<ChatProvider>();

    chatProvider.clearCurrentChat();
    if (!context.mounted) return;
    chatController.setMessages([]);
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
    final isStreaming =
        context.watch<ChatProvider>().state == ChatState.streaming;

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
        body: Column(
          children: [
            Expanded(
              child: ChatMessageList(
                chatController: chatController,
                scrollController: scrollController,
                currentUser: _currentUser,
                agent: _agent,
                streamingMessageId: _streamingMessageId,
                pendingAudioMessageId: _pendingAudioMessageId,
                onNewChat: _handleNewChat,
                onLoadCurrentMessages: loadCurrentMessages,
                onOptionSelected: (label) => sendMessage(label),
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
