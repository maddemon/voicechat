import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_scaffold.dart';
import '../domain/models/chat.dart' as models;
import '../domain/models/message.dart' as domain;
import '../domain/models/project.dart';
import '../providers/chat_provider.dart';
import '../providers/project_provider.dart';
import '../providers/recording_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/tts_provider.dart';
import '../providers/voice_chat_service_provider.dart';
import '../utils/dialogs.dart';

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

  Widget _buildWelcomeView() {
    final theme = Theme.of(context);
    final projectProvider = context.watch<ProjectProvider>();
    final recentProjects = List<Project>.from(projectProvider.projects)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final recentProjectsLimited = recentProjects.length > 3
        ? recentProjects.sublist(0, 3)
        : recentProjects;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('开始', style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          )),
          const SizedBox(height: 12),
          _ActionCard(
            icon: Icons.chat_bubble_outline,
            title: '新对话',
            subtitle: '开始一个新的对话',
            onTap: () => _handleNewChat(),
          ),
          _ActionCard(
            icon: Icons.folder_open,
            title: '新主题',
            subtitle: '创建一个定制主题',
            onTap: () => showCreateProjectDialog(context),
          ),
          _ActionCard(
            icon: Icons.settings,
            title: '设置',
            subtitle: '配置 API 和参数',
            onTap: () => context.go('/settings'),
          ),
          const SizedBox(height: 24),
          Text('最近', style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          )),
          const SizedBox(height: 12),
          if (recentProjectsLimited.isNotEmpty)
            ...recentProjectsLimited.map((project) => ListTile(
              leading: const Icon(Icons.folder),
              title: Text(project.name),
              subtitle: const Text('主题'),
              onTap: () {
                context.read<ProjectProvider>().setCurrentProject(project);
                _loadCurrentMessages();
              },
            )),
          _RecentChatList(onChatTap: (chatId) async {
            final chatProvider = context.read<ChatProvider>();
            final chat = await chatProvider.repository.getChat(chatId);
            if (chat != null && context.mounted) {
              await chatProvider.switchChat(chat);
            }
          }),
        ],
      ),
    );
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
                    emptyChatListBuilder: (context) => _buildWelcomeView(),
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

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8.0),
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        onTap: onTap,
      ),
    );
  }
}

class _RecentChatList extends StatefulWidget {
  final void Function(String chatId) onChatTap;

  const _RecentChatList({required this.onChatTap});

  @override
  State<_RecentChatList> createState() => _RecentChatListState();
}

class _RecentChatListState extends State<_RecentChatList> {
  List<models.Chat>? _recentChats;
  bool _isLoading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadRecentChats();
  }

  Future<void> _loadRecentChats() async {
    if (!_isLoading) return;
    try {
      final chatProvider = context.read<ChatProvider>();
      final chats = await chatProvider.repository.getRecentChats(3);
      if (mounted) {
        setState(() {
          _recentChats = chats;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16.0),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_recentChats == null || _recentChats!.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8.0),
        child: Text(
          '暂无最近的聊天记录',
          style: TextStyle(color: Theme.of(context).colorScheme.outline),
        ),
      );
    }

    return Column(
      children: _recentChats!.map((chat) {
        final title = chat.title.length > 30
            ? '${chat.title.substring(0, 30)}...'
            : chat.title;
        return ListTile(
          leading: const Icon(Icons.chat),
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            _formatTime(chat.updatedAt),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.outline,
            ),
          ),
          onTap: () => widget.onChatTap(chat.id),
        );
      }).toList(),
    );
  }

  static String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    if (diff.inDays < 7) return '${diff.inDays} 天前';
    return '${time.month}/${time.day}';
  }
}

/// Custom composer with voice/text mode and recording visual feedback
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

class _VoiceComposerState extends State<_VoiceComposer>
    with SingleTickerProviderStateMixin {
  bool _isVoiceMode = true;
  final _key = GlobalKey();
  late AnimationController _waveController;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(covariant _VoiceComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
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
    return _isVoiceMode ? _buildVoiceMode() : _buildTextMode();
  }

  Widget _buildVoiceMode() {
    final recordingProvider = context.watch<RecordingProvider>();
    final isRecording = recordingProvider.isRecording;
    final isCancelling = recordingProvider.isCancelling;

    if (isRecording && !_waveController.isAnimating) {
      _waveController.repeat();
    } else if (!isRecording && _waveController.isAnimating) {
      _waveController.stop();
    }

    return Container(
      key: _key,
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).padding.bottom,
      ).add(const EdgeInsets.all(8.0)),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onLongPressStart: (_) => widget.onVoiceStart(),
              onLongPressMoveUpdate: (details) {
                final offset = details.localPosition.dy;
                recordingProvider.setCancelling(offset < -80.0);
              },
              onLongPressEnd: (_) {
                if (recordingProvider.isCancelling) {
                  recordingProvider.cancelRecording();
                } else {
                  widget.onVoiceEnd();
                }
                recordingProvider.setCancelling(false);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: isCancelling
                      ? LinearGradient(colors: [
                          Colors.red.shade400,
                          Colors.red.shade700,
                        ])
                      : LinearGradient(colors: [
                          Colors.green.shade300,
                          Colors.green.shade600,
                        ]),
                ),
                child: Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isRecording)
                        _buildWaveform(recordingProvider.currentAmplitude),
                      const SizedBox(width: 8),
                      Icon(
                        isCancelling ? Icons.cancel : Icons.mic,
                        color: Colors.white,
                        size: 28,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isCancelling ? '松手取消' : '按住说话',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.keyboard),
            onPressed: () => setState(() => _isVoiceMode = false),
            tooltip: '键盘输入',
          ),
        ],
      ),
    );
  }

  Widget _buildWaveform(double amplitude) {
    const barCount = 5;
    final normalizedAmplitude = (amplitude / 1000).clamp(0.0, 1.0);

    return SizedBox(
      height: 24,
      width: 30,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: List.generate(barCount, (index) {
          final height = 4.0 + (normalizedAmplitude * 20.0);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            width: 3,
            height: height,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(2),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildTextMode() {
    final theme = context.select(
      (ChatTheme t) => (
        bodyMedium: t.typography.bodyMedium,
        onSurface: t.colors.onSurface,
        surfaceContainerHigh: t.colors.surfaceContainerHigh,
        surfaceContainerLow: t.colors.surfaceContainerLow,
      ),
    );

    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).padding.bottom,
      ).add(const EdgeInsets.all(8.0)),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.mic),
            onPressed: () => setState(() => _isVoiceMode = true),
          ),
          // Text input with long press to switch to voice
          Expanded(
            child: GestureDetector(
              onLongPressStart: (_) {
                setState(() => _isVoiceMode = true);
                widget.onVoiceStart();
              },
              onLongPressEnd: (_) => widget.onVoiceEnd(),
              child: TextField(
                controller: widget.textController,
                focusNode: widget.focusNode,
                decoration: InputDecoration(
                  hintText: '输入消息...',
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
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: Icon(
              widget.isStreaming ? Icons.stop_circle : Icons.send,
            ),
            onPressed: widget.isStreaming
                ? widget.onStop
                : () => _handleSubmitted(widget.textController.text),
          ),
        ],
      ),
    );
  }
}
