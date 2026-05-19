import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:provider/provider.dart';

import '../app_scaffold.dart';
import '../domain/models/message.dart' as domain;
import '../providers/chat_provider.dart';
import '../providers/project_provider.dart';
import '../providers/recording_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/tts_provider.dart';
import '../providers/voice_chat_service_provider.dart';
import '../utils/markdown_sanitizer.dart';
import '../widgets/project_home_view.dart';
import '../widgets/voice_composer.dart';
import '../widgets/voice_recording_overlay.dart';
import '../widgets/welcome_view.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late InMemoryChatController _chatController;
  final ScrollController _scrollController = ScrollController();
  final _currentUser = const User(id: 'user');
  final _agent = const User(id: 'agent');
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final GlobalKey _composerKey = GlobalKey();
  StreamSubscription<ChatProvider>? _providerSubscription;
  bool _isStreaming = false;
  ChatState _previousState = ChatState.idle;
  bool _isComposerMaximized = false;

  // 流式响应占位消息 ID，用于在 ChatController 中显示中间内容
  static const String _streamingPlaceholderId = '_streaming_';

  @override
  void initState() {
    super.initState();
    _chatController = InMemoryChatController();
    _initStreamListener();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chatProvider = context.read<ChatProvider>();
      final projectProvider = context.read<ProjectProvider>();
      chatProvider.loadChats(projectProvider.currentProject?.id);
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

      if (provider.state == ChatState.error && _previousState != ChatState.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.errorMessage),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      }

      // 流式进行中：实时更新占位消息让用户看到中间内容
      if (_isStreaming) {
        _updateStreamingContent(
          provider.currentStreamingContent,
          provider.currentStreamingReasoning,
        );
      }

      if (wasStreaming && !_isStreaming) {
        _removeStreamingPlaceholder();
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

    if (chatProvider.currentChat == null) {
      await chatProvider.createChat(projectId: projectProvider.currentProject?.id);
    }

    await _chatController.insertMessage(
      TextMessage(
        id: 'pending_${DateTime.now().millisecondsSinceEpoch}',
        authorId: _currentUser.id,
        createdAt: DateTime.now().toUtc(),
        text: text.trim(),
      ),
    );
    _textController.clear();
    _scrollToBottom();

    try {
      await chatProvider.sendMessage(
        project: projectProvider.currentProject,
        content: text.trim(),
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
      await chatProvider.createChat(projectId: projectProvider.currentProject?.id);
    }

    // 乐观 UI：先插入语音识别中的占位消息
    final pendingId = 'pending_voice_${DateTime.now().millisecondsSinceEpoch}';
    await _chatController.insertMessage(
      TextMessage(
        id: pendingId,
        authorId: _currentUser.id,
        createdAt: DateTime.now().toUtc(),
        text: '🎙️ 语音识别中…',
      ),
    );
    _scrollToBottom();

    await chatProvider.sendAudioMessage(
      project: projectProvider.currentProject,
      audioPath: audioPath,
      xunfeiAppId: settingsProvider.settings.xunfeiAppId,
      xunfeiApiKey: settingsProvider.settings.xunfeiApiKey,
      xunfeiApiSecret: settingsProvider.settings.xunfeiApiSecret,
    );
    if (!mounted) return;

    // 移除语音识别占位消息，由 _loadCurrentMessages 替换为真实消息
    final msgs = _chatController.messages.toList();
    msgs.removeWhere((m) => m.id == pendingId);
    _chatController.setMessages(msgs);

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
          _chatController.setMessages([]);
          _focusNode.requestFocus();
          return;
        }
      }
    }

    // 没有空聊天才创建新的
    await chatProvider.createChat(projectId: projectProvider.currentProject?.id);
    _chatController.setMessages([]);
  }

  /// 更新流式占位消息内容
  void _updateStreamingContent(String content, String reasoning) {
    final fullText = reasoning.isNotEmpty
        ? '<think>$reasoning</think>\n\n$content'
        : content;

    final existing = _chatController.messages
        .whereType<TextMessage>()
        .firstWhere(
          (m) => m.id == _streamingPlaceholderId,
          orElse: () => TextMessage(
            id: '',
            authorId: '',
            createdAt: DateTime.now().toUtc(),
            text: '',
          ),
        );

    if (existing.id.isEmpty) {
      _chatController.insertMessage(
        TextMessage(
          id: _streamingPlaceholderId,
          authorId: _agent.id,
          createdAt: DateTime.now().toUtc(),
          text: fullText,
        ),
      );
      _scrollToBottom();
      return;
    }

    if (existing.text == fullText) return;

    _chatController.updateMessage(
      existing,
      TextMessage(
        id: _streamingPlaceholderId,
        authorId: _agent.id,
        createdAt: existing.createdAt,
        text: fullText,
      ),
    );
  }

  /// 流式完成后移除占位消息
  void _removeStreamingPlaceholder() {
    final existing = _chatController.messages
        .whereType<TextMessage>()
        .firstWhere(
          (m) => m.id == _streamingPlaceholderId,
          orElse: () => TextMessage(
            id: '',
            authorId: '',
            createdAt: DateTime.now().toUtc(),
            text: '',
          ),
        );
    if (existing.id.isNotEmpty) {
      _chatController.removeMessage(existing);
    }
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
            final projectProvider = context.watch<ProjectProvider>();
            final chatTitle = chatProvider.currentChat?.title ?? '对话';
            if (projectProvider.currentProject != null) {
              return Text('${projectProvider.currentProject!.name} - $chatTitle');
            }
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
          Consumer<VoiceChatServiceProvider>(
            builder: (context, service, _) {
              if (service.isBluetoothRecording) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 6,
                    horizontal: 16,
                  ),
                  color: Colors.green.shade100,
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Colors.green,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '蓝牙录音中...',
                        style: TextStyle(
                          color: Colors.green.shade800,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
          Expanded(
            child: Consumer<ChatProvider>(
              builder: (context, chatProvider, _) {
                if (chatProvider.state == ChatState.loading &&
                    _chatController.messages.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (chatProvider.messages.isEmpty &&
                    chatProvider.currentStreamingContent.isEmpty) {
                  if (chatProvider.currentChat == null) {
                    final project = context.watch<ProjectProvider>().currentProject;
                    if (project != null) {
                      return ProjectHomeView(
                        project: project,
                        onNewChat: _handleNewChat,
                        onChatSelected: () {
                          _loadCurrentMessages();
                          setState(() {});
                        },
                      );
                    }
                    return WelcomeView(
                      onNewChat: _handleNewChat,
                      onChatSelected: () {
                        _loadCurrentMessages();
                        setState(() {});
                      },
                    );
                  }
                  return _EmptyChatView(
                    projectName: context.watch<ProjectProvider>().currentProject?.name,
                  );
                }

                return Chat(
                  currentUserId: _currentUser.id,
                  chatController: _chatController,
                  resolveUser: (id) => Future.value(
                    id == _currentUser.id ? _currentUser : _agent,
                  ),
                  theme: ChatTheme.fromThemeData(theme),
                  builders: Builders(
                    chatAnimatedListBuilder: (context, itemBuilder) {
                      return ChatAnimatedList(
                        scrollController: _scrollController,
                        itemBuilder: itemBuilder,
                        insertAnimationDuration: Duration.zero,
                        removeAnimationDuration: Duration.zero,
                      );
                    },
                    composerBuilder: (context) => const SizedBox.shrink(),
                    textMessageBuilder: (
                      context,
                      message,
                      index, {
                      required isSentByMe,
                      groupStatus,
                    }) {
                      final isStreamingMessage =
                          message.id == _streamingPlaceholderId;
                      final displayText = isStreamingMessage && !isSentByMe
                          ? MarkdownSanitizer.sanitize(message.text)
                          : message.text;

                      final baseTextStyle = TextStyle(
                        color: isSentByMe
                            ? theme.colorScheme.onPrimary
                            : theme.colorScheme.onSurface,
                        fontSize: 15.0,
                      );

                      Widget contentWidget;
                      if (isSentByMe) {
                        contentWidget = SelectableText(
                          displayText,
                          style: baseTextStyle,
                        );
                      } else {
                        final isDark = theme.brightness == Brightness.dark;
                        final codeBackground = isDark
                            ? theme.colorScheme.surfaceContainer
                            : theme.colorScheme.surfaceContainerHighest;
                        final blockquoteBorderColor = isDark
                            ? theme.colorScheme.primary.withValues(alpha: 0.5)
                            : theme.colorScheme.primary.withValues(alpha: 0.3);
                        final blockquoteBackground = isDark
                            ? theme.colorScheme.surfaceContainer.withValues(alpha: 0.5)
                            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5);

                        final markdownStyle =
                            MarkdownStyleSheet.fromTheme(theme).copyWith(
                          p: baseTextStyle,
                          h1: baseTextStyle.copyWith(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                          h2: baseTextStyle.copyWith(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                          h3: baseTextStyle.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                          h4: baseTextStyle.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                          h5: baseTextStyle.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                          h6: baseTextStyle.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                          code: baseTextStyle.copyWith(
                            fontFamily: 'monospace',
                            backgroundColor: codeBackground,
                          ),
                          codeblockDecoration: BoxDecoration(
                            color: codeBackground,
                            borderRadius: BorderRadius.circular(8),
                            border: isDark
                                ? Border.all(
                                    color: theme.colorScheme.outline.withValues(
                                      alpha: 0.2,
                                    ),
                                  )
                                : null,
                          ),
                          blockquote: baseTextStyle.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.7,
                            ),
                            fontStyle: FontStyle.italic,
                          ),
                          blockquoteDecoration: BoxDecoration(
                            color: blockquoteBackground,
                            borderRadius: BorderRadius.circular(4),
                            border: Border(
                              left: BorderSide(
                                color: blockquoteBorderColor,
                                width: 3,
                              ),
                            ),
                          ),
                          listBullet: baseTextStyle,
                          a: baseTextStyle.copyWith(
                            color: theme.colorScheme.primary,
                            decoration: TextDecoration.underline,
                          ),
                          horizontalRuleDecoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(
                                color: theme.dividerColor.withValues(
                                  alpha: 0.5,
                                ),
                                width: 1,
                              ),
                            ),
                          ),
                          tableHead: baseTextStyle.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          tableBorder: TableBorder.all(
                            color: theme.dividerColor.withValues(alpha: 0.3),
                            width: 1,
                          ),
                          tableCellsPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                        );
                        contentWidget = MarkdownBody(
                          data: displayText,
                          styleSheet: markdownStyle,
                          selectable: true,
                        );
                      }

                      final reasoningText = isStreamingMessage
                          ? context.read<ChatProvider>().currentStreamingReasoning
                          : null;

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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (reasoningText != null && reasoningText.isNotEmpty)
                              _ReasoningPanel(
                                reasoning: reasoningText,
                                isStreaming: isStreamingMessage && _isStreaming,
                              ),
                            contentWidget,
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
          Consumer<RecordingProvider>(
            builder: (context, recordingProvider, _) {
              final composer = Stack(
                children: [
                  VoiceComposer(
                    key: _composerKey,
                    textController: _textController,
                      focusNode: _focusNode,
                      isStreaming: _isStreaming,
                      hintText: '输入消息或按住说话',
                      onSend: _sendMessage,
                      onStop: () => context.read<ChatProvider>().cancelStreaming(),
                      onVoiceStart: () =>
                          context.read<RecordingProvider>().startRecording(),
                      onVoiceEnd: _handleVoiceSend,
                      onMaximizeChanged: (maximized) {
                        setState(() {
                          _isComposerMaximized = maximized;
                        });
                      },
                    ),
                    if (recordingProvider.isRecording)
                      const VoiceRecordingOverlay(),
                  ],
                );
              if (_isComposerMaximized) {
                return Expanded(child: composer);
              }
              return composer;
            },
          ),
          const SizedBox.shrink(),
        ],
      ),
    );
  }
}

class _ReasoningPanel extends StatefulWidget {
  final String reasoning;
  final bool isStreaming;

  const _ReasoningPanel({
    required this.reasoning,
    required this.isStreaming,
  });

  @override
  State<_ReasoningPanel> createState() => _ReasoningPanelState();
}

class _ReasoningPanelState extends State<_ReasoningPanel> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainer.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.isStreaming)
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: theme.colorScheme.primary.withValues(alpha: 0.7),
                    ),
                  )
                else
                  Icon(
                    Icons.psychology_outlined,
                    size: 14,
                    color: theme.colorScheme.primary.withValues(alpha: 0.7),
                  ),
                const SizedBox(width: 6),
                Text(
                  widget.isStreaming ? '正在思考...' : '已思考',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: 14,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ],
            ),
          ),
        ),
        AnimatedCrossFade(
          firstChild: const SizedBox.shrink(),
          secondChild: Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainer.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(8),
              border: Border(
                left: BorderSide(
                  color: theme.colorScheme.primary.withValues(alpha: 0.3),
                  width: 2,
                ),
              ),
            ),
            child: MarkdownBody(
              data: widget.reasoning,
              styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                p: TextStyle(
                  fontSize: 13,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  height: 1.4,
                ),
                code: TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  backgroundColor: theme.colorScheme.surfaceContainer,
                ),
              ),
            ),
          ),
          crossFadeState: _expanded
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          duration: const Duration(milliseconds: 200),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _EmptyChatView extends StatelessWidget {
  final String? projectName;

  const _EmptyChatView({this.projectName});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.chat_bubble_outline,
            size: 64,
            color: theme.colorScheme.primary.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Text(
            projectName ?? '新对话',
            style: theme.textTheme.titleLarge?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '开始输入消息，或按住话筒按钮说话',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }
}
