import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:provider/provider.dart';

import '../app_scaffold.dart';
import '../domain/models/message.dart' as domain;
import '../providers/chat_provider.dart';
import '../providers/project_provider.dart';
import '../providers/recording_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/tts_provider.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late ChatController _chatController;
  final ScrollController _scrollController = ScrollController();
  final _currentUser = const User(id: 'user');
  final _agent = const User(id: 'agent');
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  StreamSubscription<ChatProvider>? _providerSubscription;
  bool _isStreaming = false;
  ChatState _previousState = ChatState.idle;

  @override
  void initState() {
    super.initState();
    _chatController = InMemoryChatController();
    _initStreamListener();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chatProvider = context.read<ChatProvider>();
      chatProvider.loadChats(null);
      if (chatProvider.currentChat != null) {
        _loadCurrentMessages();
      }
    });
  }

  void _initStreamListener() {
    _providerSubscription = context
        .read<ChatProvider>()
        .stream
        .listen((provider) {
      if (!mounted) return;
      final wasStreaming = _isStreaming;
      _isStreaming = provider.state == ChatState.streaming;

      if (_previousState == ChatState.loading && provider.state == ChatState.idle) {
        _loadCurrentMessages();
      }

      if (wasStreaming && !_isStreaming) {
        _loadCurrentMessages();
        _speakLastAssistantMessage(provider);
      }

      final title = provider.lastGeneratedTitle;
      if (title.isNotEmpty) {
        setState(() {});
      }

      _previousState = provider.state;
    });
  }

  void _loadCurrentMessages() {
    final chatProvider = context.read<ChatProvider>();
    _chatController.setMessages(
      chatProvider.messages.map(_toChatUiMessage).toList(),
    );
    _scrollToBottom();
  }

  TextMessage _toChatUiMessage(domain.ChatMessage msg) {
    return TextMessage(
      id: msg.id,
      authorId: msg.role == domain.MessageRole.user ? _currentUser.id : _agent.id,
      createdAt: msg.timestamp.toUtc(),
      text: msg.content,
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage(String text) async {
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

    // Insert user message into Chat UI
    await _chatController.insertMessage(
      TextMessage(
        id: 'pending_${DateTime.now().millisecondsSinceEpoch}',
        authorId: _currentUser.id,
        createdAt: DateTime.now().toUtc(),
        text: text.trim(),
      ),
    );
    _textController.clear();

    // Send to backend
    await chatProvider.sendMessage(project: projectProvider.currentProject, content: text.trim());
    // Replace pending message with real one from DB
    _loadCurrentMessages();
  }

  Future<void> _handleVoiceSend() async {
    final recordingProvider = context.read<RecordingProvider>();
    if (!recordingProvider.isRecording) return;

    final audioPath = await recordingProvider.stopRecording();
    if (audioPath == null || !mounted) return;

    final projectProvider = context.read<ProjectProvider>();
    final settingsProvider = context.read<SettingsProvider>();

    if (!settingsProvider.hasApiKey) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在设置中配置 API Key')),
      );
      return;
    }

    context.read<ChatProvider>().updateApiKey(settingsProvider.apiKey);

    // Send audio to backend (which does ASR + LLM)
    await context.read<ChatProvider>().sendAudioMessage(
          project: projectProvider.currentProject,
          audioPath: audioPath,
          xunfeiAppId: settingsProvider.settings.xunfeiAppId,
          xunfeiApiKey: settingsProvider.settings.xunfeiApiKey,
          xunfeiApiSecret: settingsProvider.settings.xunfeiApiSecret,
        );
    if (!mounted) return;
    _loadCurrentMessages();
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
    await chatProvider.createChat(projectId: projectProvider.currentProject?.id);
    _chatController.setMessages([]);
  }

  @override
  void dispose() {
    _providerSubscription?.cancel();
    _chatController.dispose();
    _textController.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () => scaffoldKey.currentState?.openDrawer(),
        ),
        title: Consumer<ChatProvider>(
          builder: (context, chatProvider, _) {
            final chatTitle = chatProvider.currentChat?.title ?? '对话';
            return Text(chatTitle);
          },
        ),
        centerTitle: true,
        actions: [
          if (_isStreaming)
            IconButton(
              icon: const Icon(Icons.stop),
              onPressed: () => context.read<ChatProvider>().cancelStreaming(),
              tooltip: '停止生成',
            ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: _handleNewChat,
            tooltip: '新对话',
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Consumer<ChatProvider>(
              builder: (context, chatProvider, _) {
                if (chatProvider.state == ChatState.loading &&
                    _chatController.messages.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }

                return Chat(
                  currentUserId: _currentUser.id,
                  chatController: _chatController,
                  resolveUser: (id) => Future.value(
                    id == _currentUser.id ? _currentUser : _agent,
                  ),
                  onMessageSend: _sendMessage,
                  theme: ChatTheme.fromThemeData(theme),
                  builders: Builders(
                    chatAnimatedListBuilder: (context, itemBuilder) {
                      return ChatAnimatedList(
                        scrollController: _scrollController,
                        itemBuilder: itemBuilder,
                      );
                    },
                    textMessageBuilder: (
                      context,
                      message,
                      index, {
                      required isSentByMe,
                      groupStatus,
                    }) {
                      return Container(
                        margin: const EdgeInsets.symmetric(vertical: 2.0),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16.0,
                          vertical: 10.0,
                        ),
                        decoration: BoxDecoration(
                          color: isSentByMe
                              ? theme.colorScheme.primary
                              : theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(20.0),
                            topRight: const Radius.circular(20.0),
                            bottomLeft: Radius.circular(isSentByMe ? 20.0 : 4.0),
                            bottomRight: Radius.circular(isSentByMe ? 4.0 : 20.0),
                          ),
                        ),
                        child: SelectableText(
                          message.text,
                          style: TextStyle(
                            color: isSentByMe
                                ? theme.colorScheme.onPrimary
                                : theme.colorScheme.onSurface,
                            fontSize: 15.0,
                          ),
                        ),
                      );
                    },
                    composerBuilder: (context) => _VoiceComposer(
                      textController: _textController,
                      focusNode: _focusNode,
                      isStreaming: _isStreaming,
                      onSend: _sendMessage,
                      onStop: () =>
                          context.read<ChatProvider>().cancelStreaming(),
                      onVoiceStart: () =>
                          context.read<RecordingProvider>().startRecording(),
                      onVoiceEnd: _handleVoiceSend,
                    ),
                    emptyChatListBuilder: (context) => Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline,
                            size: 64.0,
                            color: theme.colorScheme.outline,
                          ),
                          const SizedBox(height: 16.0),
                          Text(
                            '开始对话吧',
                            style: TextStyle(
                              fontSize: 18.0,
                              color: theme.colorScheme.outline,
                            ),
                          ),
                          const SizedBox(height: 8.0),
                          Text(
                            '输入文字开始聊天，或长按输入框语音输入',
                            style: TextStyle(
                              fontSize: 14.0,
                              color: theme.colorScheme.outline.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Consumer<ChatProvider>(
            builder: (context, chatProvider, _) {
              if (chatProvider.state == ChatState.error) {
                return Container(
                  width: double.infinity,
                  color: theme.colorScheme.errorContainer,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Text(
                    chatProvider.errorMessage,
                    style: TextStyle(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }
}

/// Custom composer with long-press for voice input
class _VoiceComposer extends StatefulWidget {
  final TextEditingController textController;
  final FocusNode focusNode;
  final bool isStreaming;
  final Future<void> Function(String) onSend;
  final VoidCallback onStop;
  final Future<void> Function() onVoiceStart;
  final Future<void> Function() onVoiceEnd;

  const _VoiceComposer({
    required this.textController,
    required this.focusNode,
    required this.isStreaming,
    required this.onSend,
    required this.onStop,
    required this.onVoiceStart,
    required this.onVoiceEnd,
  });

  @override
  State<_VoiceComposer> createState() => _VoiceComposerState();
}

class _VoiceComposerState extends State<_VoiceComposer> {
  final _key = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(covariant _VoiceComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted) return;
    final renderBox = _key.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox != null) {
      final height = renderBox.size.height;
      final bottomSafeArea = MediaQuery.of(context).padding.bottom;
      context
          .read<ComposerHeightNotifier?>()
          ?.setHeight(height - bottomSafeArea);
    }
  }

  Future<void> _handleSubmitted(String text) async {
    if (text.trim().isNotEmpty) {
      await widget.onSend(text.trim());
      widget.textController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.select(
      (ChatTheme t) => (
        bodyMedium: t.typography.bodyMedium,
        onSurface: t.colors.onSurface,
        surfaceContainerHigh: t.colors.surfaceContainerHigh,
        surfaceContainerLow: t.colors.surfaceContainerLow,
      ),
    );
    final recordingProvider = context.watch<RecordingProvider>();

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: ClipRect(
        child: Container(
          key: _key,
          color: theme.surfaceContainerLow,
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).padding.bottom,
          ).add(const EdgeInsets.all(8.0)),
          child: Row(
            children: [
              // Voice button - long press to record
              GestureDetector(
                onLongPressStart: (_) => widget.onVoiceStart(),
                onLongPressEnd: (_) => widget.onVoiceEnd(),
                child: Icon(
                  recordingProvider.isRecording
                      ? Icons.mic
                      : Icons.mic_none,
                  color: recordingProvider.isRecording
                      ? Colors.red
                      : theme.onSurface.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(width: 8),
              // Text input
              Expanded(
                child: TextField(
                  controller: widget.textController,
                  focusNode: widget.focusNode,
                  decoration: InputDecoration(
                    hintText: recordingProvider.isRecording
                        ? '正在录音...'
                        : '输入消息...',
                    hintStyle: theme.bodyMedium.copyWith(
                      color: theme.onSurface.withValues(alpha: 0.5),
                    ),
                    border: const OutlineInputBorder(
                      borderSide: BorderSide.none,
                      borderRadius: BorderRadius.all(Radius.circular(24)),
                    ),
                    filled: true,
                    fillColor: theme.surfaceContainerHigh.withValues(alpha: 0.8),
                    hoverColor: Colors.transparent,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                  style: theme.bodyMedium.copyWith(
                    color: theme.onSurface,
                  ),
                  onSubmitted: _handleSubmitted,
                  textInputAction: TextInputAction.send,
                  minLines: 1,
                  maxLines: 3,
                  enabled: !recordingProvider.isRecording,
                ),
              ),
              const SizedBox(width: 8),
              // Send/Stop button
              IconButton(
                icon: Icon(
                  widget.isStreaming ? Icons.stop_circle : Icons.send,
                ),
                color: theme.onSurface.withValues(alpha: 0.5),
                onPressed: widget.isStreaming
                    ? widget.onStop
                    : () => _handleSubmitted(widget.textController.text),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
