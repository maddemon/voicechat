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
import 'chat/chat_app_bar.dart';
import 'chat/chat_composer.dart';
import 'chat/chat_message_list.dart';
import '../widgets/bluetooth_recording_banner.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late InMemoryChatController chatController;
  final ScrollController scrollController = ScrollController();
  final _currentUser = const User(id: 'user');
  final _agent = const User(id: 'agent');
  final TextEditingController textController = TextEditingController();
  final FocusNode focusNode = FocusNode();
  final GlobalKey composerKey = GlobalKey();
  StreamSubscription<ChatProvider>? _providerSubscription;
  bool isStreaming = false;
  ChatState _previousState = ChatState.idle;
  bool isComposerMaximized = false;
  bool deepThinkingEnabled = false;

  // 流式响应占位消息 ID，用于在 ChatController 中显示中间内容
  static const String streamingPlaceholderId = '_streaming_';

  @override
  void initState() {
    super.initState();
    chatController = InMemoryChatController();
    // 从设置中加载深度思考状态
    final settingsProvider = context.read<SettingsProvider>();
    deepThinkingEnabled = settingsProvider.settings.deepThinkingEnabled;
    dev.log('[ChatScreen] initState - model: ${settingsProvider.settings.model}, deepThinking: $deepThinkingEnabled', name: 'Debug');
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
  void initStreamListener() {
    // 监听 ChatProvider 的状态变化
    _providerSubscription = context
        .read<ChatProvider>()
        .stream
        .listen((provider) {
      if (!mounted) return;
      final wasStreaming = isStreaming;
      isStreaming = provider.state == ChatState.streaming;

      if (_previousState == ChatState.loading && provider.state == ChatState.idle) {
        loadCurrentMessages();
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

      // 流式进行中：触发重建以更新占位消息
      if (isStreaming) {
        updateStreamingPlaceholder();
        // 强制重建 ChatMessageList，确保流式内容实时显示
        setState(() {});
      }

      if (wasStreaming && !isStreaming) {
        removeStreamingPlaceholder();
        loadCurrentMessages();
        _speakLastAssistantMessage(provider);
      }

      final title = provider.lastGeneratedTitle;
      if (title.isNotEmpty) {
        setState(() {});
      }

      _previousState = provider.state;
    });

    // 监听 SettingsProvider 的变化，同步深度思考状态
    context.read<SettingsProvider>().addListener(() {
      if (!mounted) return;
      final settingsProvider = context.read<SettingsProvider>();
      if (deepThinkingEnabled != settingsProvider.settings.deepThinkingEnabled) {
        setState(() {
          deepThinkingEnabled = settingsProvider.settings.deepThinkingEnabled;
        });
      }
    });
  }

  void loadCurrentMessages() {
    final chatProvider = context.read<ChatProvider>();

    // 如果正在 streaming，排除最后一条 assistant 消息（正在生成的）
    // 流式内容由 textMessageBuilder 直接通过 ChatProvider 获取并显示
    List<domain.ChatMessage> messagesToShow;
    if (isStreaming && chatProvider.messages.isNotEmpty && chatProvider.messages.last.role == domain.MessageRole.assistant) {
      messagesToShow = chatProvider.messages.take(chatProvider.messages.length - 1).toList();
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
      authorId: msg.role == domain.MessageRole.user ? _currentUser.id : _agent.id,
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
      await chatProvider.createChat(projectId: projectProvider.currentProject?.id);
    }

    textController.clear();
    // 不直接插入消息到 chatController，由 loadCurrentMessages 统一加载
    // 避免消息重复（ChatProvider 也会将消息加入 _messages）

    try {
      final deepThinkingEnabled = settingsProvider.settings.deepThinkingEnabled;
      final model = settingsProvider.settings.model;
      dev.log('[ChatScreen] Sending message with model: $model, deepThinking: $deepThinkingEnabled', name: 'Debug');
      await chatProvider.sendMessage(
        project: projectProvider.currentProject,
        content: text.trim(),
        deepThinkingEnabled: deepThinkingEnabled,
        settings: settingsProvider.settings,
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
    await chatController.insertMessage(
      TextMessage(
        id: pendingId,
        authorId: _currentUser.id,
        createdAt: DateTime.now().toUtc(),
        text: '🎙️ 语音识别中…',
      ),
    );
    scrollToBottom();

    await chatProvider.sendAudioMessage(
      project: projectProvider.currentProject,
      audioPath: audioPath,
      xunfeiAppId: settingsProvider.settings.xunfeiAppId,
      xunfeiApiKey: settingsProvider.settings.xunfeiApiKey,
      xunfeiApiSecret: settingsProvider.settings.xunfeiApiSecret,
      settings: settingsProvider.settings,
    );
    if (!mounted) return;

    // 移除语音识别占位消息,由 _loadCurrentMessages 替换为真实消息
    final msgs = chatController.messages.toList();
    msgs.removeWhere((m) => m.id == pendingId);
    chatController.setMessages(msgs);
    
    loadCurrentMessages();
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
    await chatProvider.createChat(projectId: projectProvider.currentProject?.id);
    chatController.setMessages([]);
  }

  /// 更新流式占位消息:确保 chatController 中始终只有一条流式占位消息
  /// 每次调用都会更新占位消息,触发 Chat widget 重建以显示最新流式内容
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
  void removeStreamingPlaceholder() {
    final existing = chatController.messages
        .whereType<TextMessage>()
        .firstWhere(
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
    _providerSubscription?.cancel();
    chatController.dispose();
    textController.dispose();
    focusNode.dispose();
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        // 点击空白处时取消输入框焦点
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
          const BluetoothRecordingBanner(),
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
              context.read<RecordingProvider>().startRecording();
            },
            onVoiceEnd: () async {
              await _handleVoiceSend();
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
