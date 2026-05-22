import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:openai_dart/openai_dart.dart' as oai;
import 'package:voicechat_app/config/app_config.dart';

import '../data/repositories/chat_repository.dart';
import '../domain/models/chat.dart';
import '../domain/models/message.dart' as domain;
import '../domain/models/project.dart';
import '../domain/models/sound_alert_type.dart';
import '../domain/models/thinking_step.dart';
import '../injection.dart';
import '../services/barge_in_detection_service.dart';
import '../services/input_content_merger.dart';
import '../services/memory_service.dart';
import '../services/nonsense_filter_service.dart';
import '../services/sherpa_onnx_model_manager.dart';
import '../services/sherpa_onnx_vad_asr_service.dart';
import '../services/voice_command_parser.dart';
import '../utils/tts_text_filter.dart';
import 'chat_provider.dart' show ChatProvider, ChatState;
import 'project_provider.dart';
import 'settings_provider.dart';
import 'sound_alert_provider.dart';
import 'tts_provider.dart';
import 'voice_chat_service_provider.dart';

enum ConversationMode {
  idle,
  listening,
  recording,
  processing,
  speaking,
}

class VoiceChatOrchestrator extends ChangeNotifier {
  final SherpaOnnxVadAsrService _vadAsrService = SherpaOnnxVadAsrService();
  final SherpaOnnxModelManager _modelManager = SherpaOnnxModelManager();
  final NonsenseFilterService _nonsenseFilter = NonsenseFilterService();
  final BargeInDetectionService _bargeInDetection = BargeInDetectionService();
  final InputContentMerger _inputMerger = InputContentMerger();

  SherpaOnnxVadAsrService get vadAsrService => _vadAsrService;

  ChatProvider? _chatProvider;
  TtsProvider? _ttsProvider;
  VoiceChatServiceProvider? _serviceProvider;
  SettingsProvider? _settingsProvider;
  SoundAlertProvider? _soundAlertProvider;

  ConversationMode _mode = ConversationMode.idle;
  String _statusText = '';
  String _partialAsrText = '';
  bool _isBargeIn = false;
  bool _isManualRecording = false;
  bool _modelsReady = false;
  bool _isDownloading = false;
  double _downloadProgress = 0;
  String _downloadStatus = '';
  bool _isVdaPaused = false;

  final double _vadThresholdNormal = 0.5;
  final double _vadThresholdDuringTts = 0.8;

  StreamSubscription? _vadEventSubscription;
  StreamSubscription? _asrResultSubscription;
  StreamSubscription? _llmSubscription;
  StreamSubscription? _bargeInConfirmationSubscription;
  StreamSubscription? _bargeInAudioSubscription;
  Timer? _memoryGenerationTimer;
  String? _pendingSwitchProjectText;
  bool _commandHandled = false;

  ConversationMode get mode => _mode;
  String get statusText => _statusText;
  String get partialAsrText => _partialAsrText;
  bool get isBargeIn => _isBargeIn;
  bool get isInConversation => _mode != ConversationMode.idle;
  bool get isManualRecording => _isManualRecording;
  bool get isBound => _chatProvider != null;
  bool get modelsReady => _modelsReady;
  bool get isDownloading => _isDownloading;
  double get downloadProgress => _downloadProgress;
  String get downloadStatus => _downloadStatus;
  bool get isVdaPaused => _isVdaPaused;

  void bindProviders({
    required ChatProvider chatProvider,
    required TtsProvider ttsProvider,
    required VoiceChatServiceProvider serviceProvider,
    required SettingsProvider settingsProvider,
    SoundAlertProvider? soundAlertProvider,
  }) {
    _chatProvider = chatProvider;
    _ttsProvider = ttsProvider;
    _serviceProvider = serviceProvider;
    _settingsProvider = settingsProvider;
    _soundAlertProvider = soundAlertProvider;

    _serviceProvider!.onConversationModeEnter = () {
      debugPrint('[Orchestrator] 蓝牙按键: 进入对话模式');
      toggleConversationMode();
    };
    _serviceProvider!.onConversationModeExit = () {
      debugPrint('[Orchestrator] 蓝牙按键: 退出对话模式');
      toggleConversationMode();
    };
    _serviceProvider!.onLongPress = () {
      debugPrint('[Orchestrator] 蓝牙长按: 创建新话题');
      _handleNewTopicIntent();
    };

    _ttsProvider!.onCompleteCallback = () {
      onTtsPlaybackComplete();
    };
  }

  Future<bool> ensureModelsReady() async {
    if (_modelsReady) return true;

    _modelsReady = await _modelManager.isAllModelsReady();
    if (_modelsReady) return true;

    _isDownloading = true;
    _downloadStatus = '解压模型...';
    _downloadProgress = 0;
    notifyListeners();

    try {
      await _modelManager.extractModelsFromAssets(
        onProgress: (status, progress) {
          _downloadStatus = status;
          _downloadProgress = progress;
          notifyListeners();
        },
      );
      _modelsReady = true;
      _isDownloading = false;
      _downloadStatus = '模型就绪';
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('模型解压失败: $e');
      _isDownloading = false;
      _downloadStatus = '模型解压失败: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> enterConversationMode() async {
    if (_mode != ConversationMode.idle) return;

    debugPrint('[Orchestrator] enterConversationMode: 开始');
    if (!await ensureModelsReady()) {
      debugPrint('[Orchestrator] 模型未就绪');
      _statusText = '模型未就绪，无法进入对话模式';
      notifyListeners();
      return;
    }

    if (!_vadAsrService.isInitialized) {
      debugPrint('[Orchestrator] 初始化 VAD+ASR...');
      final silenceDuration =
          _settingsProvider?.settings.vadMinSilenceDuration ?? 3.0;
      debugPrint('[Orchestrator] VAD初始化: minSilenceDuration=$silenceDuration');
      final ok =
          await _vadAsrService.initialize(minSilenceDuration: silenceDuration);
      if (!ok) {
        debugPrint('[Orchestrator] VAD+ASR 初始化失败');
        _statusText = 'VAD+ASR 初始化失败';
        notifyListeners();
        return;
      }
    } else {
      final silenceDuration =
          _settingsProvider?.settings.vadMinSilenceDuration ?? 3.0;
      if (_vadAsrService.currentMinSilenceDuration != silenceDuration) {
        debugPrint(
            '[Orchestrator] VAD设置变更，重建实例: minSilenceDuration ${_vadAsrService.currentMinSilenceDuration}→$silenceDuration');
        final ok = await _vadAsrService.forceReinitialize(
            minSilenceDuration: silenceDuration);
        if (!ok) {
          debugPrint('[Orchestrator] VAD重建失败');
          _statusText = 'VAD重建失败';
          notifyListeners();
          return;
        }
      }
    }

    await _ensureCurrentChat();

    _mode = ConversationMode.listening;
    _statusText = '对话模式：监听中...';
    _isBargeIn = false;
    notifyListeners();
    debugPrint('[Orchestrator] 进入监听模式，启动 VAD');

    await _startVadListening();
  }

  Future<void> exitConversationMode() async {
    _memoryGenerationTimer?.cancel();
    await _autoGenerateMemory();

    _mode = ConversationMode.idle;
    _statusText = '';
    _partialAsrText = '';
    _isBargeIn = false;
    _pendingSwitchProjectText = null;
    _cancelAllSubscriptions();
    notifyListeners();

    await _vadAsrService.stopListening();
    await _ttsProvider?.stop();
    _serviceProvider?.clearConversationMode();
  }

  Future<void> toggleConversationMode() async {
    debugPrint('[Orchestrator] toggleConversationMode: current mode=$_mode');
    if (_mode == ConversationMode.idle) {
      await enterConversationMode();
    } else {
      await exitConversationMode();
    }
  }

  Future<bool> startManualRecording() async {
    if (_isManualRecording) return true;

    if (_mode == ConversationMode.speaking) {
      debugPrint('[Orchestrator] 语音键盘启动时检测到TTS播放中，直接打断');
      _executeBargeIn();
    }

    if (_vadAsrService.isListening) {
      try {
        await _vadAsrService.stopListening();
        _cancelVadSubscriptions();
        _isVdaPaused = true;
        debugPrint('[Orchestrator] VDA已暂停，切换为手动录音');
      } catch (e) {
        debugPrint('[Orchestrator] VDA暂停失败: $e');
        return false;
      }
    }

    _isManualRecording = true;
    _mode = ConversationMode.recording;
    _statusText = '手动录音中...';
    _partialAsrText = '';
    notifyListeners();
    debugPrint('[Orchestrator] 手动录音开始，VDA已暂停');
    return true;
  }

  Future<void> stopManualRecording() async {
    if (!_isManualRecording) return;
    _isManualRecording = false;
    debugPrint('[Orchestrator] 手动录音结束，恢复VDA');
    _mode = ConversationMode.listening;
    _statusText = '对话模式：监听中...';
    notifyListeners();
    await _startVadListening();
  }

  Future<void> pauseVdaForVoiceKeyboard() async {
    if (_isVdaPaused || _mode == ConversationMode.idle) return;

    debugPrint('[Orchestrator] 语音键盘启动，暂停VDA');
    _isVdaPaused = true;

    try {
      await _vadAsrService.stopListening();
      _cancelVadSubscriptions();
      debugPrint('[Orchestrator] VDA暂停成功');
    } catch (e) {
      debugPrint('[Orchestrator] VDA暂停失败: $e');
      _isVdaPaused = false;
    }
  }

  Future<void> resumeVdaForVoiceKeyboard() async {
    if (!_isVdaPaused) return;

    debugPrint('[Orchestrator] 语音键盘发送完成，恢复VDA');
    _isVdaPaused = false;

    if (_mode != ConversationMode.idle) {
      _mode = ConversationMode.listening;
      _statusText = '对话模式：监听中...';
      notifyListeners();
      await _startVadListening();
    }
  }

  Future<void> _startVadListening() async {
    // 如果VAD已在运行，只重置定时器，不取消订阅（避免中断语音检测）
    if (_vadAsrService.isListening) {
      await _vadAsrService.restartListening();
      return;
    }

    _cancelVadSubscriptions();

    _vadEventSubscription = _vadAsrService.vadEventStream.listen((event) {
      if (_mode == ConversationMode.idle) return;
      debugPrint('[Orchestrator] VAD event: $event');
      switch (event) {
        case VadEvent.speechStart:
          _onVadSpeechStart();
          break;
        case VadEvent.speechEnd:
          _onVadSpeechEnd();
          break;
      }
    });

    _asrResultSubscription = _vadAsrService.asrResultStream.listen((text) {
      _onAsrResult(text);
    });

    await _vadAsrService.startListening();
  }

  void _onVadSpeechStart() {
    _commandHandled = false;
    if (_mode == ConversationMode.listening) {
      _mode = ConversationMode.recording;
      _statusText = '对话模式：录音中...';
      _partialAsrText = '';
      notifyListeners();
    } else if (_mode == ConversationMode.speaking) {
      _handleBargeIn();
    } else if (_mode == ConversationMode.processing) {
      _handleThinkingBargeIn();
    }
  }

  void _handleBargeIn() {
    _isBargeIn = true;
    _statusText = '对话模式：确认打断中...';
    notifyListeners();

    _bargeInConfirmationSubscription?.cancel();
    _bargeInAudioSubscription?.cancel();

    _bargeInDetection.cancelDetection();

    _bargeInConfirmationSubscription =
        _bargeInDetection.confirmationStream.listen((confirmed) {
      _bargeInConfirmationSubscription?.cancel();
      _bargeInConfirmationSubscription = null;
      _bargeInAudioSubscription?.cancel();
      _bargeInAudioSubscription = null;

      if (confirmed) {
        debugPrint('[Orchestrator] 打断二次确认通过，执行打断');
        _executeBargeIn();
      } else {
        debugPrint('[Orchestrator] 打断二次确认失败(噪音)，忽略');
        _isBargeIn = false;
        _statusText = '对话模式：AI 回复中...';
        notifyListeners();
      }
    });

    bool detectionStarted = false;
    _bargeInAudioSubscription = _vadAsrService.audioChunkStream.listen((chunk) {
      if (!detectionStarted) {
        _bargeInDetection.startDetection(chunk);
        detectionStarted = true;
      } else {
        _bargeInDetection.feedAudioChunk(chunk);
      }
    });
  }

  void _handleThinkingBargeIn() {
    _llmSubscription?.cancel();
    _llmSubscription = null;
    _chatProvider?.cancelStreaming();

    debugPrint('[Orchestrator] 思考被打断，保持VAD继续监听用户说话');

    _mode = ConversationMode.listening;
    _statusText = '对话模式：思考已打断，继续监听...';
    notifyListeners();

    // 不调用 _startVadListening()，保持当前 VAD 状态
    // 用户正在说的话会被 VAD 继续捕获，speechEnd 后触发 ASR 识别
  }

  Future<void> _onVadSpeechEnd() async {
    if (_mode == ConversationMode.recording) {
      _mode = ConversationMode.processing;
      _statusText = '对话模式：处理中...';
      notifyListeners();

      await _vadAsrService.stopListening();
    } else if (_mode == ConversationMode.listening) {
      // 思考打断后的 speechEnd，VAD 内部已完成 ASR 识别
      // 不处理，让 VAD 继续运行等待下一轮
    }
  }

  void _executeBargeIn() {
    final currentAsrText = _partialAsrText.trim();
    if (currentAsrText.isNotEmpty) {
      _inputMerger.setPending(currentAsrText);
    }

    debugPrint('[Orchestrator] 打断TTS: 停止播放，保持VAD继续监听');
    _ttsProvider?.stop();

    _isBargeIn = true;
    _mode = ConversationMode.recording;
    _statusText = '对话模式：打断录音中...';
    notifyListeners();

    // 保持VAD继续运行，不主动停止，直到用户自然说完
    _llmSubscription?.cancel();
    _llmSubscription = null;
    _chatProvider?.cancelStreaming();
  }

  Future<void> _onAsrResult(String asrText) async {
    debugPrint('[Orchestrator] ASR 结果: "$asrText" mode=$_mode');

    if (_mode == ConversationMode.speaking) {
      debugPrint('[Orchestrator] 当前为speaking模式(打断确认失败)，忽略ASR结果');
      return;
    }

    if (_commandHandled) {
      debugPrint('[Orchestrator] 已处理过当前语音段，忽略后续结果');
      return;
    }

    _memoryGenerationTimer?.cancel();

    final filterResult = _nonsenseFilter.filter(asrText);
    if (!filterResult.isValid) {
      debugPrint(
          '[Orchestrator] 无语义文本，丢弃: "$asrText" (匹配规则: ${filterResult.matchedRules})');
      _mode = ConversationMode.listening;
      _statusText = '对话模式：监听中...';
      _partialAsrText = '';
      notifyListeners();
      return;
    }

    String textToSend = filterResult.filteredText;
    if (_inputMerger.hasPending) {
      final previous = _inputMerger.pendingInputText;
      textToSend = _inputMerger.merge(previous, filterResult.filteredText);
      _inputMerger.clearPending();
      debugPrint(
          '[Orchestrator] 内容合并: previous="$previous", current="${filterResult.filteredText}", merged="$textToSend"');

      _chatProvider?.updateLastUserMessage(textToSend);
    }

    _partialAsrText = '';
    notifyListeners();

    if (_pendingSwitchProjectText != null) {
      _commandHandled = true;
      await _resolveProjectSwitch(textToSend);
      return;
    }

    final commandResult = VoiceCommandParser.parse(textToSend);
    if (commandResult != null) {
      _commandHandled = true;
      await _executeVoiceCommand(commandResult);
      return;
    }

    _commandHandled = true;
    _processWithLlm(textToSend);
  }

  Future<void> _processWithLlm(String userText) async {
    if (userText.trim().isEmpty) {
      _mode = ConversationMode.listening;
      _statusText = '对话模式：监听中...';
      notifyListeners();
      await _startVadListening();
      return;
    }

    _ttsProvider?.stop();
    _llmSubscription?.cancel();
    _llmSubscription = null;
    _chatProvider?.cancelStreaming();

    _mode = ConversationMode.processing;
    _statusText = '对话模式：AI 思考中...';
    notifyListeners();

    try {
      final chatProvider = _chatProvider;
      if (chatProvider == null) return;

      final apiKey = _settingsProvider?.settings.deepseekApiKey ?? '';
      if (apiKey.isNotEmpty) {
        chatProvider.updateApiKey(apiKey);
      }

      if (chatProvider.currentChat == null) {
        await _ensureCurrentChat();
        if (chatProvider.currentChat == null) {
          debugPrint('[Orchestrator] 无法创建聊天，放弃本次请求');
          _mode = ConversationMode.listening;
          _statusText = '对话模式：监听中...';
          notifyListeners();
          await _startVadListening();
          return;
        }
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
      if (isFirstMessage) {
        _generateChatTitle(currentChat.id, userText);
      }

      final history = await repo.getHistory(currentChat.id);
      final project = chatProvider.currentChat != null
          ? await repo.getChat(currentChat.id).then((c) => null)
          : null;

      final stream = repo.chatStream(
        project: project ?? Project(id: '', name: '默认'),
        history: history,
        userMessage: userText,
      );

      chatProvider.currentStreamingContent = '';
      chatProvider.currentStreamingReasoning = '';
      chatProvider.isInThinkTag = false;
      chatProvider.state = ChatState.streaming;
      chatProvider.notify();

      // 在LLM流式输出前启动VAD，允许用户在思考/播报期间说话打断
      await _startVadListening();

      _llmSubscription = stream.listen(
        (token) {
          if (_mode == ConversationMode.idle) return;
          if (chatProvider.currentStreamingContent.isEmpty &&
              chatProvider.currentStreamingReasoning.isEmpty) {
            _soundAlertProvider?.onSoundTrigger(SoundAlertType.llmStart);
          }
          chatProvider.processToken(token);
          chatProvider.startTypingAnimation();
        },
        onDone: () {
          chatProvider.typingTimer?.cancel();
          if (chatProvider.tokenBuffer.isNotEmpty ||
              chatProvider.reasoningBuffer.isNotEmpty) {
            chatProvider.flushBuffers();
          }
          _onLlmStreamComplete();
        },
        onError: (e) {
          debugPrint('LLM 流式错误: $e');
          chatProvider.cancelStreaming();
          _mode = ConversationMode.listening;
          _statusText = '对话模式：监听中...';
          notifyListeners();
          _startVadListening();
        },
      );
    } catch (e) {
      debugPrint('LLM 请求失败: $e');
      _mode = ConversationMode.listening;
      _statusText = '对话模式：监听中...';
      notifyListeners();
      await _startVadListening();
    }
  }

  Future<void> _onLlmStreamComplete() async {
    if (_mode != ConversationMode.processing) return;

    final chatProvider = _chatProvider;
    final contentForTts = chatProvider?.currentStreamingContent ?? '';
    final reasoning = chatProvider?.currentStreamingReasoning ?? '';

    chatProvider?.currentStreamingContent = '';
    chatProvider?.currentStreamingReasoning = '';
    chatProvider?.state = ChatState.idle;
    chatProvider?.notify();

    _mode = ConversationMode.speaking;
    _statusText = '对话模式：AI 回复中...';
    notifyListeners();

    if (contentForTts.isNotEmpty && _ttsProvider != null) {
      final ttsText = TtsTextFilter.filterForTts(contentForTts);
      if (ttsText.isNotEmpty) {
        await _vadAsrService.updateVadThresholdAsync(_vadThresholdDuringTts);
        _ttsProvider!.speak(ttsText).catchError((e) {
          debugPrint('TTS 播放失败: $e');
          onTtsPlaybackComplete();
        });
      } else {
        debugPrint('TTS: 过滤后文本为空，跳过播报');
        onTtsPlaybackComplete();
      }
    } else {
      onTtsPlaybackComplete();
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
        unawaited(_saveAssistantMessage(fullContent, thinkingSteps: tSteps)
            .then((_) => chatProvider.loadMessages()));
      }
    }

    _startVadListening();

    _memoryGenerationTimer?.cancel();
    _memoryGenerationTimer = Timer(const Duration(seconds: 3), () {
      _autoGenerateMemory();
    });
  }

  Future<void> _executeVoiceCommand(VoiceCommandResult result) async {
    switch (result.command) {
      case VoiceCommand.newTopic:
        await _handleNewTopicIntent();
      case VoiceCommand.adjustSpeed:
        final delta =
            result.speedDirection == SpeedDirection.faster ? 0.1 : -0.1;
        final newSpeed = await _ttsProvider!.adjustSpeed(delta);
        _ttsProvider
            ?.speak('语速已调整为${newSpeed.toStringAsFixed(1)}倍')
            .catchError((_) {});
        _resetToListening();
      case VoiceCommand.stopSpeaking:
        _ttsProvider?.stop();
        _resetToListening();
      case VoiceCommand.resumeSpeaking:
        await _handleResumeSpeaking();
      case VoiceCommand.switchProject:
        await _handleSwitchProject(result.projectName);
    }
  }

  void _resetToListening() {
    _mode = ConversationMode.listening;
    _statusText = '对话模式：监听中...';
    _isBargeIn = false;
    _partialAsrText = '';
    notifyListeners();
    _startVadListening();
  }

  Future<void> _handleResumeSpeaking() async {
    if (_chatProvider == null) {
      _resetToListening();
      return;
    }
    final messages = _chatProvider!.messages;
    domain.ChatMessage? lastAssistant;
    for (var i = messages.length - 1; i >= 0; i--) {
      if (messages[i].role == domain.MessageRole.assistant) {
        lastAssistant = messages[i];
        break;
      }
    }
    if (lastAssistant == null || lastAssistant.content.isEmpty) {
      _ttsProvider?.speak('没有可播放的内容').catchError((_) {});
      _resetToListening();
      return;
    }
    final ttsText = TtsTextFilter.filterForTts(lastAssistant.content);
    if (ttsText.isEmpty) {
      _resetToListening();
      return;
    }
    _mode = ConversationMode.speaking;
    _statusText = '对话模式：AI 回复中...';
    notifyListeners();
    await _vadAsrService.updateVadThresholdAsync(_vadThresholdDuringTts);
    _ttsProvider!.speak(ttsText).catchError((e) {
      debugPrint('TTS resume 失败: $e');
      onTtsPlaybackComplete();
    });
    _startVadListening();
  }

  Future<void> _handleSwitchProject(String? projectName) async {
    final projectProvider = getIt<ProjectProvider>();
    final projects = projectProvider.projects;

    if (projects.isEmpty) {
      _ttsProvider?.speak('没有可用的主题').catchError((_) {});
      _resetToListening();
      return;
    }

    if (projectName == null || projectName.isEmpty) {
      final names = projects.map((p) => p.name).join('、');
      _ttsProvider?.speak('你想切换到哪个主题？当前有：$names').catchError((_) {});
      _pendingSwitchProjectText = '';
      _resetToListening();
      return;
    }

    await _matchProjectByLlm(projects, projectName, projectProvider);
    _pendingSwitchProjectText = null;
    _resetToListening();
  }

  Future<void> _resolveProjectSwitch(String text) async {
    _pendingSwitchProjectText = null;
    final projectProvider = getIt<ProjectProvider>();
    final projects = projectProvider.projects;
    await _matchProjectByLlm(projects, text, projectProvider);
    _pendingSwitchProjectText = null;
    _resetToListening();
  }

  Future<void> _matchProjectByLlm(
    List<Project> projects,
    String query,
    ProjectProvider projectProvider,
  ) async {
    final currentProject = projectProvider.currentProject;
    final indexedNames = <String>[];
    for (var i = 0; i < projects.length; i++) {
      indexedNames.add('$i: "${projects[i].name}"');
    }
    final projectListText = indexedNames.join('\n');

    try {
      final chatRepo = getIt<ChatRepository>();
      final response = await chatRepo.callLlmSync(
        messages: [
          oai.ChatMessage.system(
            '你是一个主题匹配助手。用户想切换到某个主题，请返回最匹配的编号。只返回数字，不要其他内容。',
          ),
          oai.ChatMessage.user(
            '用户说："$query"\n\n'
            '可用主题：\n$projectListText\n\n'
            '当前主题是："${currentProject.name}"。\n'
            '请返回最匹配的主题编号（仅数字），都不匹配返回 -1。',
          ),
        ],
        model: AppConfig.defaultModel,
        temperature: 0.0,
      );

      final match = RegExp(r'-?\d+').firstMatch(response.trim());
      if (match == null) {
        _ttsProvider?.speak('没找到匹配的主题').catchError((_) {});
        return;
      }

      final index = int.tryParse(match.group(0)!);
      if (index == null || index < 0 || index >= projects.length) {
        _ttsProvider?.speak('没找到匹配的主题').catchError((_) {});
        return;
      }

      final target = projects[index];
      projectProvider.setCurrentProject(target);
      _ttsProvider?.speak('已切换到${target.name}').catchError((_) {});
    } catch (e) {
      debugPrint('[Orchestrator] LLM项目匹配失败: $e');
      _fuzzyMatchProject(projects, query, projectProvider);
    }
  }

  void _fuzzyMatchProject(
    List<Project> projects,
    String query,
    ProjectProvider projectProvider,
  ) {
    var bestIndex = -1;
    var bestScore = 999;

    for (var i = 0; i < projects.length; i++) {
      final name = projects[i].name;
      if (name.contains(query) || query.contains(name)) {
        bestIndex = i;
        break;
      }
      final dist = VoiceCommandParser.levenshteinDistance(name, query);

      if (dist < bestScore) {
        bestScore = dist;
        bestIndex = i;
      }
    }

    if (bestIndex >= 0 && bestScore <= 3) {
      projectProvider.setCurrentProject(projects[bestIndex]);
      _ttsProvider?.speak('已切换到${projects[bestIndex].name}').catchError((_) {});
    } else {
      _ttsProvider?.speak('没找到匹配的主题').catchError((_) {});
    }
  }

  Future<void> _saveAssistantMessage(
    String text, {
    List<ThinkingStep> thinkingSteps = const [],
  }) async {
    if (text.isEmpty) return;
    final chat = _chatProvider?.currentChat;
    if (chat == null) return;
    try {
      await _chatProvider!.repository.saveAssistantMessage(
        chatId: chat.id,
        content: text,
        thinkingSteps: thinkingSteps,
      );
    } catch (e) {
      debugPrint('保存助手消息失败: $e');
    }
  }

  Future<void> _ensureCurrentChat() async {
    final chatProvider = _chatProvider;
    if (chatProvider == null) return;

    if (chatProvider.currentChat == null) {
      try {
        final projectProvider = getIt<ProjectProvider>();
        await chatProvider.createChat(
            projectId: projectProvider.currentProject.id);
        debugPrint('对话模式：自动创建新聊天 ${chatProvider.currentChat?.id}');
      } catch (e) {
        debugPrint('创建聊天失败: $e');
      }
    }
  }

  Future<void> _handleNewTopicIntent() async {
    debugPrint('[Orchestrator] 创建新话题');

    _llmSubscription?.cancel();
    _llmSubscription = null;
    _chatProvider?.cancelStreaming();
    _ttsProvider?.stop();

    try {
      final projectProvider = getIt<ProjectProvider>();
      final projectId = projectProvider.currentProject.id;
      final chat = await _chatProvider!.createChat(projectId: projectId);
      debugPrint('[Orchestrator] 新话题已创建: ${chat.id}');
    } catch (e) {
      debugPrint('[Orchestrator] 创建新话题失败: $e');
      return;
    }

    if (_mode != ConversationMode.idle) {
      _mode = ConversationMode.listening;
      _statusText = '新对话已创建，监听中...';
      _isBargeIn = false;
      _partialAsrText = '';
      notifyListeners();
    }

    _ttsProvider?.speak('话题已创建').catchError((_) {
      debugPrint('[Orchestrator] 新话题TTS播报失败');
    });
    await Future.delayed(const Duration(seconds: 2));
    if (_mode != ConversationMode.idle) {
      await _startVadListening();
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

  Future<void> onTtsPlaybackComplete() async {
    if (_mode == ConversationMode.speaking && !_isBargeIn) {
      _mode = ConversationMode.listening;
      _statusText = '对话模式：监听中...';
      _isBargeIn = false;
      await _vadAsrService.updateVadThresholdAsync(_vadThresholdNormal);
      notifyListeners();
    }
  }

  void _cancelVadSubscriptions() {
    _vadEventSubscription?.cancel();
    _vadEventSubscription = null;
    _asrResultSubscription?.cancel();
    _asrResultSubscription = null;
  }

  void _cancelAllSubscriptions() {
    _cancelVadSubscriptions();
    _llmSubscription?.cancel();
    _llmSubscription = null;
    _bargeInConfirmationSubscription?.cancel();
    _bargeInConfirmationSubscription = null;
    _bargeInAudioSubscription?.cancel();
    _bargeInAudioSubscription = null;
  }

  @override
  void dispose() {
    _memoryGenerationTimer?.cancel();
    _cancelAllSubscriptions();
    _vadAsrService.dispose();
    super.dispose();
  }

  Future<void> _autoGenerateMemory() async {
    try {
      final memoryService = getIt<MemoryService>();
      if (!memoryService.shouldGenerateMemory()) return;

      final chatProvider = _chatProvider;
      if (chatProvider == null) return;
      final chat = chatProvider.currentChat;
      if (chat == null) return;

      final summary = chat.summary;
      if (summary.isEmpty) return;

      final messages = chatProvider.messages;
      final recentCount = messages.length > 10 ? 10 : messages.length;
      final recentMessages = messages
          .skip(messages.length - recentCount)
          .map((m) =>
              '${m.role == domain.MessageRole.user ? '用户' : 'AI'}：${m.content}')
          .join('\n');

      await memoryService.generateMemory(
        chatId: chat.id,
        chatSummary: summary,
        recentMessages: recentMessages,
        projectId: chat.projectId,
      );

      memoryService.resetTurnCount();
    } catch (e) {
      debugPrint('自动记忆生成失败: $e');
    }
  }
}
