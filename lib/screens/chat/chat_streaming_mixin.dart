import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:provider/provider.dart';

import '../../providers/chat_provider.dart';
import '../../providers/settings_provider.dart';

mixin ChatStreamingMixin<T extends StatefulWidget> on State<T> {
  InMemoryChatController get chatController;
  ScrollController get scrollController;

  ChatState get previousState;
  set previousState(ChatState v);

  String get previousTitle;
  set previousTitle(String v);

  bool get deepThinkingEnabled;
  set deepThinkingEnabled(bool v);

  VoidCallback get onLoadCurrentMessages;
  Function(ChatProvider) get onSpeakLastAssistantMessage;
  String get streamingMessageId;

  StreamSubscription<ChatProvider>? _providerSubscription;
  bool _wasPendingAudio = false;

  void initStreamListener() {
    final context = this.context;
    _providerSubscription?.cancel();

    final chatProvider = context.read<ChatProvider>();
    if (chatProvider.state == ChatState.streaming) {
      onLoadCurrentMessages();
    }
    _wasPendingAudio = chatProvider.isPendingAudio;

    _providerSubscription =
        context.read<ChatProvider>().stream.listen((provider) {
      if (!mounted) return;

      final isPendingAudio = provider.isPendingAudio;
      if (isPendingAudio != _wasPendingAudio) {
        _wasPendingAudio = isPendingAudio;
        onLoadCurrentMessages();
        setState(() {});
      }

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

      if (provider.state == ChatState.streaming) {
        if (previousState != ChatState.streaming) {
          onLoadCurrentMessages();
          _onStreamingStarted(provider);
        }
        _updateStreamingMessage(provider);
        setState(() {});
      }

      if (previousState == ChatState.streaming &&
          provider.state == ChatState.idle) {
        onLoadCurrentMessages();
        _onStreamingEnded(provider);
        onSpeakLastAssistantMessage(provider);
      }

      final title = provider.lastGeneratedTitle;
      if (title.isNotEmpty && title != previousTitle) {
        previousTitle = title;
        setState(() {});
      }

      previousState = provider.state;
    });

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

  void _onStreamingStarted(ChatProvider provider) {
    final settings = context.read<SettingsProvider>();
    if (settings.settings.ttsEnabled) {
      provider.enableStreamingTts();
    }
  }

  void _onStreamingEnded(ChatProvider provider) {
    provider.flushStreamingTtsRemainder();
  }

  void _updateStreamingMessage(ChatProvider provider) {
    final existingIndex =
        chatController.messages.indexWhere((m) => m.id == streamingMessageId);
    if (existingIndex >= 0) {
      chatController.updateMessage(
        chatController.messages[existingIndex],
        TextMessage(
          id: streamingMessageId,
          authorId: 'agent',
          createdAt: DateTime.now().toUtc(),
          text: provider.fullStreamingContent,
        ),
      );
    }
  }

  void disposeStreaming() {
    _providerSubscription?.cancel();
  }
}
