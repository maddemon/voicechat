import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:provider/provider.dart';

import '../../providers/chat_provider.dart';
import '../../providers/settings_provider.dart';
import '../../utils/scroll_utils.dart' as scroll_utils;

/// 抽取自 _ChatScreenState 的流式消息处理逻辑
/// 使用 mixin 需要在 _ChatScreenState 中把字段改为 public
mixin ChatStreamingMixin<T extends StatefulWidget> on State<T> {
  InMemoryChatController get chatController;
  ScrollController get scrollController;
  bool get isStreaming;
  set isStreaming(bool v);
  ChatState get previousState;
  set previousState(ChatState v);
  String get streamingPlaceholderId;
  String get agentId;
  String get previousTitle;
  set previousTitle(String v);
  VoidCallback get onLoadCurrentMessages;
  Function(ChatProvider) get onSpeakLastAssistantMessage;

  StreamSubscription<ChatProvider>? _providerSubscription;
  bool get deepThinkingEnabled;
  set deepThinkingEnabled(bool v);

  void initStreamListener() {
    final context = this.context;
    _providerSubscription?.cancel();

    final chatProvider = context.read<ChatProvider>();
    if (chatProvider.currentChat != null &&
        chatProvider.isChatStreaming(chatProvider.currentChat!.id)) {
      isStreaming = true;
      onLoadCurrentMessages();
      updateStreamingPlaceholder();
    } else if (chatProvider.state == ChatState.streaming) {
      isStreaming = true;
    }

    _providerSubscription =
        context.read<ChatProvider>().stream.listen((provider) {
      if (!mounted) return;
      final wasStreaming = isStreaming;
      isStreaming = provider.state == ChatState.streaming;

      if (previousState == ChatState.loading &&
          provider.state == ChatState.idle) {
        onLoadCurrentMessages();
      }

      if (provider.state == ChatState.error &&
          previousState != ChatState.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.errorMessage),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      }

      if (isStreaming) {
        if (!wasStreaming) {
          onLoadCurrentMessages();
        }
        updateStreamingPlaceholder();
        setState(() {});
      }

      if (wasStreaming && !isStreaming) {
        removeStreamingPlaceholder();
        onLoadCurrentMessages();
        onSpeakLastAssistantMessage(provider);
      }

      final title = provider.lastGeneratedTitle;
      if (title.isNotEmpty && title != previousTitle) {
        previousTitle = title;
        setState(() {});
      }

      previousState = provider.state;
    });

    // 监听 SettingsProvider 的变化，同步深度思考状态
    context.read<SettingsProvider>().addListener(() {
      if (!mounted) return;
      final settingsProvider = context.read<SettingsProvider>();
      if (deepThinkingEnabled !=
          settingsProvider.settings.deepThinkingEnabled) {
        setState(() {
          deepThinkingEnabled = settingsProvider.settings.deepThinkingEnabled;
        });
      }
    });
  }

  void updateStreamingPlaceholder() {
    if (!isStreaming) return;
    final context = this.context;
    final provider = context.read<ChatProvider>();
    final content = provider.fullStreamingContent;
    final reasoning = provider.currentStreamingReasoning;

    if (content.isEmpty && reasoning.isEmpty) return;

    final existingIndex = chatController.messages
        .indexWhere((m) => m.id == streamingPlaceholderId);

    final placeholderMsg = TextMessage(
      id: streamingPlaceholderId,
      authorId: agentId,
      createdAt: DateTime.now().toUtc(),
      text: content,
    );

    if (existingIndex >= 0) {
      chatController.updateMessage(
        chatController.messages[existingIndex],
        placeholderMsg,
      );
    } else {
      chatController.insertMessage(placeholderMsg);
      _scrollToBottom();
    }
  }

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
    }
  }

  void _scrollToBottom() => scroll_utils.scrollToBottom(scrollController);

  void disposeStreaming() {
    _providerSubscription?.cancel();
  }
}
