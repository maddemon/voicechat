import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:voicechat_app/config/app_config.dart';

import '../../data/repositories/project_repository.dart';
import '../../domain/models/chat.dart';
import '../../domain/models/project.dart';
import '../../domain/models/sound_alert_type.dart';
import '../../domain/models/thinking_step.dart';
import '../../utils/tts_text_filter.dart';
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
    _chatProvider?.cancelStreaming();

    onModeChanged(ConversationMode.processing, '对话模式：AI 思考中...');

    try {
      final chatProvider = _chatProvider;
      if (chatProvider == null) return;

      final apiKey = _settingsProvider?.settings.deepseekApiKey ?? '';
      if (apiKey.isNotEmpty) {
        chatProvider.updateApiKey(apiKey);
      }

      if (chatProvider.currentChat == null) {
        debugPrint('[LlmHandler] 无法创建聊天，放弃本次请求');
        onModeChanged(ConversationMode.listening, '对话模式：监听中...');
        await startVadListening();
        return;
      }
      final currentChat = chatProvider.currentChat!;

      final repo = chatProvider.repository;
      await repo.saveUserMessage(
        chatId: currentChat.id,
        content: userText,
      );

      _soundAlertProvider?.onSoundTrigger(SoundAlertType.sendSuccess);

      await chatProvider.loadMessages();

      final isFirstMessage = chatProvider.messages.length <= 1;

      final history = await repo.getHistory(currentChat.id);
      final chat = await repo.getChat(currentChat.id);
      Project? project;
      if (chat?.projectId != null && _projectRepository != null) {
        project = await _projectRepository!.getById(chat!.projectId!);
      }

      final stream = repo.chatStream(
        project: project ?? Project(id: '', name: '默认'),
        history: history,
        userMessage: userText,
      );

      chatProvider.currentStreamingContent = '';
      chatProvider.currentStreamingReasoning = '';
      chatProvider.resetThinkTag();
      chatProvider.state = ChatState.streaming;
      chatProvider.notify();

      await startVadListening();

      _llmSubscription = stream.listen(
        (token) {
          if (chatProvider.currentStreamingContent.isEmpty &&
              chatProvider.currentStreamingReasoning.isEmpty) {
            _soundAlertProvider?.onSoundTrigger(SoundAlertType.llmStart);
          }
          chatProvider.processToken(token);
          chatProvider.startTypingAnimation();
        },
        onDone: () {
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
    required double vadThresholdDuringTts,
    required Future<void> Function(double) updateVadThreshold,
    required void Function(ConversationMode, String) onModeChanged,
    required Future<void> Function() startVadListening,
    required void Function() scheduleMemoryGeneration,
  }) async {
    final chatProvider = _chatProvider;
    final contentForTts = chatProvider?.currentStreamingContent ?? '';
    final reasoning = chatProvider?.currentStreamingReasoning ?? '';

    chatProvider?.currentStreamingContent = '';
    chatProvider?.currentStreamingReasoning = '';
    chatProvider?.state = ChatState.idle;
    chatProvider?.notify();

    onModeChanged(ConversationMode.speaking, '对话模式：AI 回复中...');

    if (contentForTts.isNotEmpty && _ttsProvider != null) {
      final ttsText = TtsTextFilter.filterForTts(contentForTts);
      if (ttsText.isNotEmpty) {
        await updateVadThreshold(vadThresholdDuringTts);
        _ttsProvider!.speak(ttsText).catchError((e) {
          debugPrint('TTS 播放失败: $e');
        });
      } else {
        debugPrint('TTS: 过滤后文本为空，跳过播报');
      }
    }

    if (chatProvider != null &&
        (contentForTts.isNotEmpty || reasoning.isNotEmpty)) {
      final chat = chatProvider.currentChat;
      if (chat != null) {
        final fullContent = reasoning.isNotEmpty
            ? '${AppConfig.thinkTag}$reasoning${AppConfig.thinkEndTag}\n\n$contentForTts'
            : contentForTts;
        final tSteps = chatProvider.thinkingSteps.map((s) {
          if (s is ReasoningStep && s.isStreaming) {
            return ReasoningStep(text: s.text, isStreaming: false);
          }
          return s;
        }).toList();
        unawaited(_saveAssistantMessage(chatProvider, fullContent,
                thinkingSteps: tSteps)
            .then((_) => chatProvider.loadMessages()));
      }
    }

    await startVadListening();
    scheduleMemoryGeneration();
  }

  Future<void> _saveAssistantMessage(
    ChatProvider chatProvider,
    String text, {
    List<ThinkingStep> thinkingSteps = const [],
  }) async {
    if (text.isEmpty) return;
    final chat = chatProvider.currentChat;
    if (chat == null) return;
    try {
      await chatProvider.repository.saveAssistantMessage(
        chatId: chat.id,
        content: text,
        thinkingSteps: thinkingSteps,
      );
    } catch (e) {
      debugPrint('保存助手消息失败: $e');
    }
  }
}

enum ConversationMode {
  idle,
  listening,
  recording,
  processing,
  speaking,
}
