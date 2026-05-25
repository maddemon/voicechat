import 'dart:async';
import 'dart:math' show sqrt;

import 'package:flutter/foundation.dart';

import '../data/repositories/chat_repository.dart';
import '../data/repositories/project_repository.dart';
import '../domain/models/message.dart' as domain;
import '../services/barge_in_detection_service.dart';
import '../services/input_content_merger.dart';
import '../services/memory_service.dart';
import '../services/nonsense_filter_service.dart';
import '../services/sherpa_onnx_model_manager.dart';
import '../services/sherpa_onnx_vad_asr_service.dart';
import '../services/voice_command_parser.dart';
import '../utils/tts_text_filter.dart';
import 'chat_provider.dart' show ChatProvider;
import 'project_provider.dart';
import 'settings_provider.dart';
import 'sound_alert_provider.dart';
import 'tts_provider.dart';
import 'voice_chat/voice_chat_llm_handler.dart';
import 'voice_chat/voice_chat_memory_handler.dart';
import 'voice_chat/voice_chat_project_handler.dart';
import 'voice_chat_service_provider.dart';

export 'voice_chat/voice_chat_llm_handler.dart' show ConversationMode;

class InvalidSpeechNotifier {
  final StreamController<void> _controller = StreamController<void>.broadcast();

  Stream<void> get stream => _controller.stream;

  void notify() {
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
  }
}

enum ConvState {
  idle,
  listening,
  recording,
  processing,
  speaking,
  confirmingBargeIn,
}

class VoiceChatOrchestrator extends ChangeNotifier {
  static const _validTransitions = <ConvState, Set<ConvState>>{
    ConvState.idle: {ConvState.listening},
    ConvState.listening: {
      ConvState.recording,
      ConvState.idle,
      ConvState.processing,
    },
    ConvState.recording: {
      ConvState.processing,
      ConvState.listening,
      ConvState.idle,
    },
    ConvState.processing: {
      ConvState.speaking,
      ConvState.listening,
      ConvState.idle
    },
    ConvState.speaking: {
      ConvState.confirmingBargeIn,
      ConvState.listening,
      ConvState.idle,
      ConvState.processing,
    },
    ConvState.confirmingBargeIn: {
      ConvState.recording,
      ConvState.speaking,
      ConvState.idle,
      ConvState.listening,
      ConvState.processing,
    },
  };

  static void _assertValidTransition(ConvState from, ConvState to) {
    final allowed = _validTransitions[from];
    if (allowed == null || !allowed.contains(to)) {
      throw StateError('非法状态转换: $from → $to');
    }
  }

  static String _defaultStatusText(ConvState state) {
    switch (state) {
      case ConvState.idle:
        return '';
      case ConvState.listening:
        return '对话模式：监听中...';
      case ConvState.recording:
        return '对话模式：录音中...';
      case ConvState.processing:
        return '对话模式：AI 思考中...';
      case ConvState.speaking:
        return '对话模式：AI 回复中...';
      case ConvState.confirmingBargeIn:
        return '对话模式：确认打断中...';
    }
  }

  final SherpaOnnxVadAsrService _vadAsrService = SherpaOnnxVadAsrService();
  final SherpaOnnxModelManager _modelManager = SherpaOnnxModelManager();
  final NonsenseFilterService _nonsenseFilter = NonsenseFilterService();
  final BargeInDetectionService _bargeInDetection = BargeInDetectionService();
  final InputContentMerger _inputMerger = InputContentMerger();
  final VoiceChatLlmHandler _llmHandler = VoiceChatLlmHandler();
  final VoiceChatMemoryHandler _memoryHandler = VoiceChatMemoryHandler();
  final VoiceChatProjectHandler _projectHandler = VoiceChatProjectHandler();
  final InvalidSpeechNotifier invalidSpeechNotifier = InvalidSpeechNotifier();
  final ValueNotifier<double> vadAmplitude = ValueNotifier<double>(0.0);

  ChatProvider? _chatProvider;
  TtsProvider? _ttsProvider;
  VoiceChatServiceProvider? _serviceProvider;
  SettingsProvider? _settingsProvider;
  SoundAlertProvider? _soundAlertProvider;

  ConversationMode _mode = ConversationMode.idle;
  ConvState _state = ConvState.idle;
  String _statusText = '';
  String _partialAsrText = '';
  bool _isManualRecording = false;
  bool _modelsReady = false;
  bool _isDownloading = false;
  double _downloadProgress = 0;
  String _downloadStatus = '';

  StreamSubscription? _vadEventSubscription;
  StreamSubscription? _asrResultSubscription;
  StreamSubscription? _amplitudeSubscription;
  StreamSubscription? _bargeInConfirmationSubscription;
  StreamSubscription? _bargeInAudioSubscription;
  Timer? _memoryGenerationTimer;
  String? _pendingSwitchProjectText;
  bool _commandHandled = false;

  ConversationMode get mode => _mode;
  ConvState get convState => _state;
  String get statusText => _statusText;
  String get partialAsrText => _partialAsrText;
  bool get isInConversation => _state != ConvState.idle;
  bool get isManualRecording => _isManualRecording;
  bool get isBound => _chatProvider != null;
  bool get modelsReady => _modelsReady;
  bool get isDownloading => _isDownloading;
  double get downloadProgress => _downloadProgress;
  String get downloadStatus => _downloadStatus;
  bool get isVdaPaused => _vadSuspended;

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
    if (_state != ConvState.idle) return;

    debugPrint('[Orchestrator] enterConversationMode: 开始');
    if (!await ensureModelsReady()) {
      debugPrint('[Orchestrator] 模型未就绪');
      _statusText = '模型未就绪，无法进入对话模式';
      notifyListeners();
      return;
    }

    if (!_vadAsrService.isInitialized) {
      debugPrint('[Orchestrator] 初始化 VAD+ASR...');
      final language = _settingsProvider?.settings.asrLanguageCode ?? 'zh';
      debugPrint('[Orchestrator] VAD初始化: language=$language');
      final ok = await _vadAsrService.initialize(language: language);
      if (!ok) {
        debugPrint('[Orchestrator] VAD+ASR 初始化失败');
        _statusText = 'VAD+ASR 初始化失败';
        notifyListeners();
        return;
      }
    } else {
      final language = _settingsProvider?.settings.asrLanguageCode ?? 'zh';
      if (_vadAsrService.currentLanguageCode != language) {
        debugPrint(
            '[Orchestrator] VAD语言变更，重建实例: ${_vadAsrService.currentLanguageCode}→$language');
        final ok = await _vadAsrService.forceReinitialize(language: language);
        if (!ok) {
          debugPrint('[Orchestrator] VAD重建失败');
          _statusText = 'VAD重建失败';
          notifyListeners();
          return;
        }
      }
    }

    await _projectHandler.ensureCurrentChat(_chatProvider);

    await _forceTransitionTo(ConvState.listening);
    debugPrint('[Orchestrator] 进入监听模式，VAD已启动');
  }

  Future<void> exitConversationMode() async {
    _memoryGenerationTimer?.cancel();
    await _memoryHandler.autoGenerateMemory(_chatProvider);

    final prev = _state;
    _exitStateSync(prev);
    _state = ConvState.idle;
    _partialAsrText = '';
    _pendingSwitchProjectText = null;
    _cancelAllSubscriptions();
    _statusText = '';
    _syncModeFromState();
    notifyListeners();

    await _exitStateAsync(prev, ConvState.idle);
    await _vadAsrService.stopAecRecorder();
    await _ttsProvider?.stop();
    _serviceProvider?.clearConversationMode();
  }

  Future<void> toggleConversationMode() async {
    debugPrint('[Orchestrator] toggleConversationMode: current state=$_state');
    if (_state == ConvState.idle) {
      await enterConversationMode();
    } else {
      await exitConversationMode();
    }
  }

  Future<bool> startManualRecording() async {
    if (_isManualRecording) return true;
    if (_state == ConvState.idle) return false;

    if (_state == ConvState.speaking || _state == ConvState.confirmingBargeIn) {
      if (_partialAsrText.trim().isNotEmpty) {
        _inputMerger.setPending(_partialAsrText.trim());
      }
      _ttsProvider?.stop();
      _llmHandler.cancelLlmSubscription();
      _chatProvider?.cancelStreaming();
    }

    await suspendVad();

    _isManualRecording = true;
    await _forceTransitionTo(ConvState.recording);
    debugPrint('[Orchestrator] 手动录音开始，VAD已暂停');
    return true;
  }

  Future<void> stopManualRecording() async {
    if (!_isManualRecording) return;
    _isManualRecording = false;
    debugPrint('[Orchestrator] 手动录音结束，恢复VAD');
    await resumeVad();
    _transitionTo(ConvState.listening);
  }

  Future<void> pauseVdaForVoiceKeyboard() async {
    await suspendVad();
  }

  Future<void> resumeVdaForVoiceKeyboard() async {
    await resumeVad();
    if (_state != ConvState.idle && _state != ConvState.listening) {
      _transitionTo(ConvState.listening);
    }
  }

  Future<void> _startVadListening() async {
    debugPrint(
        '[Orchestrator] _startVadListening: isListening=${_vadAsrService.isListening}');
    if (_vadAsrService.isListening) {
      await _vadAsrService.restartListening();
      return;
    }

    _cancelVadSubscriptions();

    _vadEventSubscription = _vadAsrService.vadEventStream.listen((event) {
      debugPrint('[Orchestrator] VAD stream 收到事件: $event, state=$_state');
      if (_state == ConvState.idle) return;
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
      debugPrint('[Orchestrator] ASR stream 收到结果: "$text"');
      _onAsrResult(text);
    });

    _amplitudeSubscription = _vadAsrService.audioChunkStream.listen((chunk) {
      if (chunk.isEmpty) return;
      final sum = chunk.map((s) => s * s).reduce((a, b) => a + b);
      final rms = sqrt(sum / chunk.length);
      vadAmplitude.value = (rms * 10.0).clamp(0.0, 1.0);
    });

    await _vadAsrService.startListening();
    debugPrint(
        '[Orchestrator] _startVadListening 完成, isListening=${_vadAsrService.isListening}, vadSub=${_vadEventSubscription != null}, asrSub=${_asrResultSubscription != null}');
  }

  void _onVadSpeechStart() {
    switch (_state) {
      case ConvState.listening:
        _transitionTo(ConvState.recording);
        break;
      case ConvState.speaking:
        _ttsProvider?.stop();
        _llmHandler.cancelLlmSubscription();
        _chatProvider?.cancelStreaming();
        _transitionTo(ConvState.confirmingBargeIn);
        break;
      case ConvState.processing:
        _transitionTo(ConvState.listening);
        break;
      default:
        break;
    }
  }

  Future<void> _onVadSpeechEnd() async {
    if (_state == ConvState.recording) {
      _exitStateAsync(ConvState.recording, ConvState.recording);
    }
  }

  Future<void> _onAsrResult(String asrText) async {
    debugPrint('[Orchestrator] ASR 结果: "$asrText" state=$_state');

    if (_state == ConvState.speaking ||
        _state == ConvState.confirmingBargeIn ||
        _state == ConvState.listening) {
      if (_commandHandled) {
        debugPrint('[Orchestrator] 已处理过当前打断语音，忽略后续结果');
        return;
      }
      _commandHandled = true;
      if (_state == ConvState.confirmingBargeIn) {
        _cancelBargeInDetection();
      }
      await _handleBargeInAsr(asrText);
      return;
    }

    if (_state != ConvState.recording) return;

    if (_commandHandled) {
      debugPrint('[Orchestrator] 已处理过当前语音段，忽略后续结果');
      return;
    }

    _memoryGenerationTimer?.cancel();

    final filterResult = _nonsenseFilter.filter(asrText);
    if (!filterResult.isValid) {
      debugPrint(
          '[Orchestrator] 无语义文本，丢弃: "$asrText" (匹配规则: ${filterResult.matchedRules})');
      invalidSpeechNotifier.notify();
      _transitionTo(ConvState.listening);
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
    _transitionTo(ConvState.processing);
    _processWithLlm(textToSend);
  }

  Future<void> _handleBargeInAsr(String asrText) async {
    final text = asrText.trim();
    if (text.isEmpty) return;

    final filterResult = _nonsenseFilter.filter(text);
    if (!filterResult.isValid) {
      debugPrint('[Orchestrator] 打断时无语义文本，丢弃: "$text"');
      return;
    }

    final processedText = filterResult.filteredText;

    if (_pendingSwitchProjectText != null) {
      _commandHandled = true;
      await _projectHandler.resolveProjectSwitch(processedText);
      _pendingSwitchProjectText = null;
      _resetToListening();
      return;
    }

    final commandResult = VoiceCommandParser.parse(processedText);
    if (commandResult != null) {
      _commandHandled = true;
      await _executeVoiceCommand(commandResult);
      return;
    }

    _commandHandled = true;
    _ttsProvider?.stop();
    _llmHandler.cancelLlmSubscription();
    _chatProvider?.cancelStreaming();
    _transitionTo(ConvState.processing);
    _processWithLlm(processedText);
  }

  void _processWithLlm(String userText) {
    _llmHandler.processWithLlm(
      userText: userText,
      startVadListening: _startVadListening,
      onModeChanged: (mode, status) {
        if (mode == ConversationMode.listening) {
          _transitionTo(ConvState.listening);
        } else if (mode == ConversationMode.processing) {
          // processing 已由 _onAsrResult 中 _transitionTo(processing) 设置，
          // 此处为 LlmHandler 内部的冗余通知，忽略
        }
      },
      onLlmStreamComplete: _onLlmStreamComplete,
    );
  }

  Future<void> _onLlmStreamComplete() async {
    debugPrint('[Orchestrator] _onLlmStreamComplete: state=$_state');
    if (_state != ConvState.processing) {
      debugPrint('[Orchestrator] _onLlmStreamComplete 跳过: state不是processing');
      return;
    }

    await _llmHandler.onLlmStreamComplete(
      onSwitchToTtsMode: () => _vadAsrService.setVadMode(VadMode.tts),
      onModeChanged: (mode, status) {
        debugPrint('[Orchestrator] onModeChanged: $mode, state=$_state');
        switch (mode) {
          case ConversationMode.speaking:
            _transitionTo(ConvState.speaking);
            break;
          case ConversationMode.listening:
            _transitionTo(ConvState.listening);
            break;
          default:
            break;
        }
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
    _partialAsrText = '';
    _transitionTo(ConvState.listening);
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
    _transitionTo(ConvState.speaking);
    _ttsProvider!.speak(ttsText).catchError((e) {
      debugPrint('TTS resume 失败: $e');
      onTtsPlaybackComplete();
    });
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

    await _forceTransitionTo(ConvState.idle);

    await _projectHandler.handleNewTopic(_chatProvider);

    if (_state == ConvState.idle) {
      _transitionTo(ConvState.listening);
    }

    _ttsProvider?.speak('话题已创建').catchError((_) {
      debugPrint('[Orchestrator] 新话题TTS播报失败');
    });
    await Future.delayed(const Duration(seconds: 2));

    if (_state == ConvState.idle) {
      _transitionTo(ConvState.listening);
    }
  }

  Future<void> onTtsPlaybackComplete() async {
    debugPrint(
        '[Orchestrator] onTtsPlaybackComplete: state=$_state, isListening=${_vadAsrService.isListening}');
    if (_state == ConvState.speaking) {
      _transitionTo(ConvState.listening);
    } else if (_state == ConvState.processing) {
      debugPrint(
          '[Orchestrator] onTtsPlaybackComplete 异常: 状态为processing，回到listening');
      _transitionTo(ConvState.listening);
    }
  }

  void _cancelVadSubscriptions() {
    _vadEventSubscription?.cancel();
    _vadEventSubscription = null;
    _asrResultSubscription?.cancel();
    _asrResultSubscription = null;
    _amplitudeSubscription?.cancel();
    _amplitudeSubscription = null;
  }

  void _cancelAllSubscriptions() {
    _cancelVadSubscriptions();
    _llmHandler.cancelLlmSubscription();
    _bargeInConfirmationSubscription?.cancel();
    _bargeInConfirmationSubscription = null;
    _bargeInAudioSubscription?.cancel();
    _bargeInAudioSubscription = null;
  }

  void _transitionTo(ConvState next, {String? statusText}) {
    if (_state == next) return;
    _assertValidTransition(_state, next);

    final prev = _state;
    debugPrint('[Orchestrator] _transitionTo: $prev → $next');
    _exitStateSync(prev);
    _state = next;
    _enterStateSync(next);

    _statusText = statusText ?? _defaultStatusText(_state);
    _syncModeFromState();
    notifyListeners();

    _exitStateAsync(prev, next);
    _enterStateAsync(next, prev);
  }

  Future<void> _forceTransitionTo(ConvState next) async {
    if (_state == next) return;

    final prev = _state;
    debugPrint('[Orchestrator] _forceTransitionTo: $prev → $next');
    _exitStateSync(prev);
    _state = next;
    _enterStateSync(next);

    _statusText = _defaultStatusText(_state);
    _syncModeFromState();
    notifyListeners();

    await _exitStateAsync(prev, next);
    await _enterStateAsync(next, prev);
  }

  void _syncModeFromState() {
    switch (_state) {
      case ConvState.confirmingBargeIn:
        _mode = ConversationMode.speaking;
        break;
      case ConvState.idle:
        _mode = ConversationMode.idle;
        break;
      case ConvState.listening:
        _mode = ConversationMode.listening;
        break;
      case ConvState.recording:
        _mode = ConversationMode.recording;
        break;
      case ConvState.processing:
        _mode = ConversationMode.processing;
        break;
      case ConvState.speaking:
        _mode = ConversationMode.speaking;
        break;
    }
  }

  void _enterStateSync(ConvState state) {
    switch (state) {
      case ConvState.idle:
        break;
      case ConvState.listening:
        _commandHandled = false;
        break;
      case ConvState.recording:
        _partialAsrText = '';
        _commandHandled = false;
        break;
      case ConvState.processing:
        break;
      case ConvState.speaking:
        break;
      case ConvState.confirmingBargeIn:
        _startBargeInDetection();
        break;
    }
  }

  void _exitStateSync(ConvState state) {
    switch (state) {
      case ConvState.idle:
      case ConvState.listening:
      case ConvState.recording:
        break;
      case ConvState.processing:
        _llmHandler.cancelLlmSubscription();
        break;
      case ConvState.speaking:
        break;
      case ConvState.confirmingBargeIn:
        _cancelBargeInDetection();
        break;
    }
  }

  Future<void> _enterStateAsync(ConvState state, ConvState expectedPrev) async {
    if (_state != state) {
      debugPrint('[Orchestrator] _enterStateAsync 跳过: 期望 $state, 当前 $_state');
      return;
    }
    debugPrint(
        '[Orchestrator] _enterStateAsync: 进入 $state, vadSuspended=$_vadSuspended, isListening=${_vadAsrService.isListening}');
    switch (state) {
      case ConvState.idle:
      case ConvState.recording:
      case ConvState.confirmingBargeIn:
        break;
      case ConvState.processing:
        await _startVadIfNotSuspended();
        break;
      case ConvState.listening:
        await _startVadIfNotSuspended();
        break;
      case ConvState.speaking:
        _vadAsrService.setVadMode(VadMode.tts);
        await _startVadIfNotSuspended();
        break;
    }
  }

  Future<void> _exitStateAsync(ConvState state, ConvState expectedNext) async {
    switch (state) {
      case ConvState.idle:
      case ConvState.listening:
      case ConvState.processing:
      case ConvState.confirmingBargeIn:
        break;
      case ConvState.recording:
        if (_vadAsrService.isListening) {
          await _vadAsrService.stopListening();
        }
        break;
      case ConvState.speaking:
        if (expectedNext != ConvState.confirmingBargeIn) {
          _vadAsrService.setVadMode(VadMode.normal);
        }
        break;
    }
  }

  Future<void> _startVadIfNotSuspended() async {
    if (_vadSuspended) return;
    await _startVadListening();
  }

  void _startBargeInDetection() {
    _bargeInConfirmationSubscription?.cancel();
    _bargeInAudioSubscription?.cancel();
    _bargeInDetection.cancelDetection();

    _bargeInConfirmationSubscription =
        _bargeInDetection.confirmationStream.listen((confirmed) {
      _bargeInConfirmationSubscription?.cancel();
      _bargeInConfirmationSubscription = null;
      _bargeInAudioSubscription?.cancel();
      _bargeInAudioSubscription = null;
      _onBargeInConfirmed(confirmed);
    });

    final recentWindows = _vadAsrService.flushRecentAudioWindows();
    bool detectionStarted = false;
    for (final window in recentWindows) {
      if (!detectionStarted) {
        _bargeInDetection.startDetection(window);
        detectionStarted = true;
      } else {
        _bargeInDetection.feedAudioChunk(window);
      }
    }

    _bargeInAudioSubscription = _vadAsrService.audioChunkStream.listen((chunk) {
      if (!detectionStarted) {
        _bargeInDetection.startDetection(chunk);
        detectionStarted = true;
      } else {
        _bargeInDetection.feedAudioChunk(chunk);
      }
    });
  }

  void _cancelBargeInDetection() {
    _bargeInConfirmationSubscription?.cancel();
    _bargeInConfirmationSubscription = null;
    _bargeInAudioSubscription?.cancel();
    _bargeInAudioSubscription = null;
    _bargeInDetection.cancelDetection();
  }

  void _onBargeInConfirmed(bool confirmed) {
    if (_state != ConvState.confirmingBargeIn) return;
    if (confirmed) {
      if (_partialAsrText.trim().isNotEmpty) {
        _inputMerger.setPending(_partialAsrText.trim());
      }
      _ttsProvider?.stop();
      _llmHandler.cancelLlmSubscription();
      _chatProvider?.cancelStreaming();
      _transitionTo(ConvState.recording);
    } else {
      _transitionTo(ConvState.listening);
    }
  }

  bool _vadSuspended = false;

  Future<void> suspendVad() async {
    if (_state == ConvState.idle || _vadSuspended) return;
    _vadSuspended = true;
    if (_vadAsrService.isListening) {
      await _vadAsrService.stopListening();
      _cancelVadSubscriptions();
    }
  }

  Future<void> resumeVad() async {
    if (!_vadSuspended) return;
    _vadSuspended = false;
    if (_state != ConvState.idle) {
      await _startVadIfNotSuspended();
    }
  }

  Future<String> recognizeFile(String audioPath) async {
    if (!_vadAsrService.isInitialized) {
      await _vadAsrService.initialize();
    }
    return _vadAsrService.recognizeFile(audioPath);
  }

  @override
  void dispose() {
    _memoryGenerationTimer?.cancel();
    _cancelAllSubscriptions();
    _vadAsrService.dispose();
    invalidSpeechNotifier.dispose();
    vadAmplitude.dispose();
    super.dispose();
  }
}
