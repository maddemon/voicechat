import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:provider/provider.dart';

import '../../domain/models/message.dart' as domain;
import '../../providers/chat_provider.dart';
import '../../providers/tts_provider.dart';
import '../chat_screen.dart';

/// 抽取自 _ChatScreenState 的流式消息处理逻辑
/// 使用 mixin 需要在 _ChatScreenState 中把字段改为 public
mixin ChatStreamingMixin<T extends StatefulWidget> on State<T> {
  // 由使用此 mixin 的 State 类提供这些字段
  InMemoryChatController get chatController;
  ScrollController get scrollController;
  bool get isStreaming;
  set isStreaming(bool v);
  ChatState get previousState;
  set previousState(ChatState v);
  String get streamingPlaceholderId;
  VoidCallback get onLoadCurrentMessages;
  Function(ChatProvider) get onSpeakLastAssistantMessage;

  StreamSubscription<ChatProvider>? _providerSubscription;

  void initStreamListener() {
    final context = this.context;
    _providerSubscription?.cancel();
    _providerSubscription = context.read<ChatProvider>().stream.listen((provider) {
      if (!mounted) return;
      final wasStreaming = isStreaming;
      isStreaming = provider.state == ChatState.streaming;

      if (previousState == ChatState.loading && provider.state == ChatState.idle) {
        onLoadCurrentMessages();
      }

      if (provider.state == ChatState.error && previousState != ChatState.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.errorMessage),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      }

      if (isStreaming) {
        updateStreamingPlaceholder();
        setState(() {});
      }

      if (wasStreaming && !isStreaming) {
        removeStreamingPlaceholder();
        onLoadCurrentMessages();
        onSpeakLastAssistantMessage(provider);
      }

      final title = provider.lastGeneratedTitle;
      if (title.isNotEmpty) {
        setState(() {});
      }

      previousState = provider.state;
    });
  }

  void updateStreamingPlaceholder() {
    if (!isStreaming) return;
    final context = this.context;
    final provider = context.read<ChatProvider>();
    final content = provider.currentStreamingContent;
    final reasoning = provider.currentStreamingReasoning;

    if (content.isEmpty && reasoning.isEmpty) return;

    final existingIndex = chatController.messages
        .indexWhere((m) => m.id == streamingPlaceholderId);

    final placeholderMsg = TextMessage(
      id: streamingPlaceholderId,
      authorId: 'agent',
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
    }
  }

  void _scrollToBottom() {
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

  void disposeStreaming() {
    _providerSubscription?.cancel();
  }
}
