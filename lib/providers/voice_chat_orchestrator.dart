import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/repositories/chat_repository.dart';
import '../data/repositories/project_repository.dart';
import '../domain/models/message.dart' as domain;
import '../services/memory_service.dart';
import '../services/barge_in_detection_service.dart';
import '../services/input_content_merger.dart';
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
import 'voice_chat/voice_chat_llm_handler.dart';
import 'voice_chat/voice_chat_memory_handler.dart';
import 'voice_chat/voice_chat_project_handler.dart';

export 'voice_chat/voice_chat_llm_handler.dart' show ConversationMode;

class VoiceChatOrchestrator extends ChangeNotifier {
  final SherpaOnnxVadAsrService _vadAsrService = SherpaOnnxVadAsrService();
  final SherpaOnnxModelManager _modelManager = SherpaOnnxModelManager();
  final NonsenseFilterService _nonsenseFilter = NonsenseFilterService();
  final BargeInDetectionService _bargeInDetection = BargeInDetectionService();
  final InputContentMerger _inputMerger = InputContentMerger();
  final VoiceChatLlmHandler _llmHandler = VoiceChatLlmHandler();
  final VoiceChatMemoryHandler _memoryHandler = VoiceChatMemoryHandler();
  final VoiceChatProjectHandler _projectHandler = VoiceChatProjectHandler();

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
    required ProjectProvider projectProvider,
    required MemoryService memoryService,
    required ChatRepository chatRepository,
    required ProjectRepository projectRepository,
    SoundAlertProvider? soundAlertProvider,
  }) {
    _chatProvider = chatProvider;
    _ttsProvider = ttsProvider;
    _serviceProvider = serviceProvider;
    _settingsProvider = settingsProvider;
    _soundAlertProvider = soundAlertProvider;

    _llmHandler.bind(
      chatProvider: chatProvider,
      ttsProvider: ttsProvider,
      settingsProvider: settingsProvider,
      projectRepository: projectRepository,
      soundAlertProvider: soundAlertProvider,
    );
    _memoryHandler.bind(memoryService);
    _projectHandler.bind(
      chatRepository: chatRepository,
      projectProvider: projectProvider,
      ttsProvider: ttsProvider,
    );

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

    await _projectHandler.ensureCurrentChat(_chatProvider);

    _mode = ConversationMode.listening;
    _statusText = '对话模式：监听中...';
    _isBargeIn = false;
    notifyListeners();
    debugPrint('[Orchestrator] 进入监听模式，启动 VAD');

    await _startVadListening();
  }

  Future<void> exitConversationMode() async {
    _memoryGenerationTimer?.cancel();
    await _memoryHandler.autoGenerateMemory(_chatProvider);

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
    _llmHandler.cancelLlmSubscription();
    _chatProvider?.cancelStreaming();

    debugPrint('[Orchestrator] 思考被打断，保持VAD继续监听用户说话');

    _mode = ConversationMode.listening;
    _statusText = '对话模式：思考已打断，继续监听...';
    notifyListeners();
  }

  Future<void> _onVadSpeechEnd() async {
    if (_mode == ConversationMode.recording) {
      _mode = ConversationMode.processing;
      _statusText = '对话模式：处理中...';
      notifyListeners();

      await _vadAsrService.stopListening();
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

    _llmHandler.cancelLlmSubscription();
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
      await _projectHandler.resolveProjectSwitch(textToSend);
      _pendingSwitchProjectText = null;
      _resetToListening();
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

  void _processWithLlm(String userText) {
    _llmHandler.processWithLlm(
      userText: userText,
      startVadListening: _startVadListening,
      onModeChanged: (mode, status) {
        _mode = mode;
        _statusText = status;
        notifyListeners();
      },
      onLlmStreamComplete: _onLlmStreamComplete,
    );
  }

  Future<void> _onLlmStreamComplete() async {
    if (_mode != ConversationMode.processing) return;

    await _llmHandler.onLlmStreamComplete(
      vadThresholdDuringTts: _vadThresholdDuringTts,
      updateVadThreshold: _vadAsrService.updateVadThresholdAsync,
      onModeChanged: (mode, status) {
        _mode = mode;
        _statusText = status;
        notifyListeners();
      },
      startVadListening: _startVadListening,
      scheduleMemoryGeneration: _scheduleMemoryGeneration,
    );
  }

  void _scheduleMemoryGeneration() {
    _memoryGenerationTimer?.cancel();
    _memoryGenerationTimer = Timer(const Duration(seconds: 3), () {
      _memoryHandler.autoGenerateMemory(_chatProvider);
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
    await _projectHandler.handleSwitchProject(projectName);
    _pendingSwitchProjectText = null;
    _resetToListening();
  }

  Future<void> _handleNewTopicIntent() async {
    debugPrint('[Orchestrator] 创建新话题');

    _llmHandler.cancelLlmSubscription();
    _chatProvider?.cancelStreaming();
    _ttsProvider?.stop();

    await _projectHandler.handleNewTopic(_chatProvider);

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
    _llmHandler.cancelLlmSubscription();
    _bargeInConfirmationSubscription?.cancel();
    _bargeInConfirmationSubscription = null;
    _bargeInAudioSubscription?.cancel();
    _bargeInAudioSubscription = null;
  }

  Future<String> recognizeFile(String audioPath) async {
    if (!_vadAsrService.isInitialized) {
      final silenceDuration =
          _settingsProvider?.settings.vadMinSilenceDuration ?? 3.0;
      await _vadAsrService.initialize(minSilenceDuration: silenceDuration);
    }
    return _vadAsrService.recognizeFile(audioPath);
  }

  @override
  void dispose() {
    _memoryGenerationTimer?.cancel();
    _cancelAllSubscriptions();
    _vadAsrService.dispose();
    super.dispose();
  }
}
