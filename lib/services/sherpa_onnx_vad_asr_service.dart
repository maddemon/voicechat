import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'aec_recorder_service.dart';
import 'sherpa_onnx_model_manager.dart';

enum VadEvent {
  speechStart,
  speechEnd,
}

enum VadMode {
  normal,
  tts,
}

class SherpaOnnxVadAsrService {
  final SherpaOnnxModelManager _modelManager = SherpaOnnxModelManager();
  final AecRecorderService _aecRecorder = AecRecorderService();

  sherpa.VoiceActivityDetector? _vad;
  sherpa.OfflineRecognizer? _recognizer;

  bool _isInitialized = false;
  bool _isListening = false;
  bool _isSpeechDetected = false;
  double _currentMinSilenceDuration = 1.5;
  double _currentThreshold = 0.5;
  int _maxRecordingDurationMs = 60000;
  Timer? _maxRecordingTimer;
  Timer? _noSpeechTimer;
  final List<Float32List> _audioBuffer = [];
  final int _preRecordingFramesMs = 300;
  final List<Float32List> _ringBuffer = [];

  final List<Float32List> _recentAudioWindows = [];
  static const int _recentAudioWindowsMax = 50;

  // 自适应静音检测
  final Stopwatch _speechSegmentStopwatch = Stopwatch();
  int _currentSpeechSegmentDurationMs = 0;
  final List<double> _recentSpeechSegmentDurations = [];
  static const int _maxRecentDurations = 5;
  final List<double> _recentEnergyLevels = [];
  static const int _energyWindowSize = 15;

  // 自适应VAD阈值
  VadMode _vadMode = VadMode.normal;
  double _ambientNoiseFloor = 0;
  bool _noiseFloorInitialized = false;
  double _lastComputedIdealThreshold = 0.5;
  int _lastAutoThresholdCheckMs = 0;
  static const int _autoThresholdCheckIntervalMs = 30000;
  static const double _ttsThresholdOffset = 0.1;
  static const double _thresholdAdjustDelta = 0.05;
  int _lastVadRecreateMs = 0;
  static const int _vadRecreateCooldownMs = 15000;

  List<Float32List> flushRecentAudioWindows() {
    final result = List<Float32List>.from(_recentAudioWindows);
    _recentAudioWindows.clear();
    return result;
  }

  final StreamController<VadEvent> _vadEventController =
      StreamController.broadcast();
  final StreamController<String> _asrResultController =
      StreamController.broadcast();
  final StreamController<Float32List> _audioChunkController =
      StreamController.broadcast();

  Stream<VadEvent> get vadEventStream => _vadEventController.stream;
  Stream<String> get asrResultStream => _asrResultController.stream;
  Stream<Float32List> get audioChunkStream => _audioChunkController.stream;
  bool get isInitialized => _isInitialized;
  bool get isListening => _isListening;
  bool get aecEnabled => _aecRecorder.aecEnabled;
  double get currentMinSilenceDuration => _currentMinSilenceDuration;
  double get currentThreshold => _currentThreshold;
  String get currentLanguageCode => _currentLanguageCode;
  int get maxRecordingDurationMs => _maxRecordingDurationMs;

  String _currentLanguageCode = 'auto';

  set maxRecordingDurationMs(int value) {
    _maxRecordingDurationMs = value.clamp(10000, 120000);
  }

  Future<bool> initialize(
      {double minSilenceDuration = 1.5, String language = 'auto'}) async {
    if (_isInitialized) return true;

    if (!await _modelManager.isAllModelsReady()) {
      debugPrint('sherpa_onnx 模型未就绪，请先下载模型');
      return false;
    }

    try {
      sherpa.initBindings();

      final vadModelPath = await _modelManager.sileroVadModelPath;

      final vadConfig = sherpa.VadModelConfig(
        sileroVad: sherpa.SileroVadModelConfig(
          model: vadModelPath,
          threshold: 0.5,
          minSilenceDuration: minSilenceDuration,
          minSpeechDuration: 0.5,
          windowSize: 512,
          maxSpeechDuration: (_maxRecordingDurationMs / 1000).toDouble(),
        ),
        numThreads: 1,
        debug: false,
      );
      _vad = sherpa.VoiceActivityDetector(
        config: vadConfig,
        bufferSizeInSeconds: 60,
      );

      final senseVoiceModelDir = await _modelManager.senseVoiceModelPath;
      final config = sherpa.OfflineRecognizerConfig(
        model: sherpa.OfflineModelConfig(
          senseVoice: sherpa.OfflineSenseVoiceModelConfig(
            model: '$senseVoiceModelDir/model.int8.onnx',
            language: language,
          ),
          tokens: '$senseVoiceModelDir/tokens.txt',
          numThreads: 2,
          provider: 'cpu',
        ),
      );
      _recognizer = sherpa.OfflineRecognizer(config);

      _isInitialized = true;
      _currentMinSilenceDuration = minSilenceDuration;
      _currentThreshold = 0.5;
      _rebuildNoiseFloor();
      _currentLanguageCode = language;
      debugPrint('sherpa_onnx VAD+ASR 初始化成功 (language=$language)');
      return true;
    } catch (e) {
      debugPrint('sherpa_onnx 初始化失败: $e');
      return false;
    }
  }

  Future<void> startListening() async {
    if (!_isInitialized || _isListening) return;

    _audioBuffer.clear();
    _ringBuffer.clear();
    _recentAudioWindows.clear();
    _recentEnergyLevels.clear();
    _speechSegmentStopwatch.stop();
    _speechSegmentStopwatch.reset();
    _currentSpeechSegmentDurationMs = 0;
    _vad?.reset();

    await _ensureAecRecorderRunning();

    _isListening = true;
    _isSpeechDetected = false;

    debugPrint('VAD+ASR 开始监听 (AEC=${_aecRecorder.aecEnabled})');
  }

  Future<void> restartListening() async {
    if (!_isInitialized) return;

    await _ensureAecRecorderRunning();
    _isSpeechDetected = false;
    _speechSegmentStopwatch.stop();
    _speechSegmentStopwatch.reset();
    _currentSpeechSegmentDurationMs = 0;
    if (!_isListening) {
      _isListening = true;
    }

    debugPrint('VAD+ASR 重新开始监听（保持VAD状态）');
  }

  Future<void> _ensureAecRecorderRunning() async {
    if (!_aecRecorder.isRecording) {
      debugPrint('[VAD+ASR] AEC录音器未运行，重新启动');
      await _aecRecorder.start((samples) {
        _processInt16Samples(samples);
      });
      if (!_aecRecorder.isRecording) {
        debugPrint('[VAD+ASR] AEC录音启动失败');
      }
    }
  }

  static const int _windowSize = 512;

  void _processInt16Samples(Int16List int16Samples) {
    final floatSamples = Float32List(int16Samples.length);
    for (var i = 0; i < int16Samples.length; i++) {
      floatSamples[i] = int16Samples[i] / 32768.0;
    }

    processAudioChunk(floatSamples);
  }

  void processAudioChunk(Float32List samples) {
    double maxAbs = 0;
    for (int i = 0; i < samples.length; i++) {
      final abs = samples[i].abs();
      if (abs > maxAbs) maxAbs = abs;
    }

    for (int i = 0; i < samples.length; i += _windowSize) {
      final end =
          (i + _windowSize > samples.length) ? samples.length : i + _windowSize;
      if (end - i < _windowSize) break;
      final chunk = Float32List.sublistView(samples, i, end);
      _feedVadWindow(chunk);
    }

    if (!_isSpeechDetected) {
      _ringBuffer.add(samples);
      final maxPreFrames =
          (_preRecordingFramesMs * 16000 / 1000 / max(samples.length, 1))
              .ceil();
      while (_ringBuffer.length > maxPreFrames) {
        _ringBuffer.removeAt(0);
      }
    }
  }

  double _calculateRmsEnergy(Float32List samples) {
    double sumSquares = 0;
    for (final s in samples) {
      sumSquares += s * s;
    }
    return sqrt(sumSquares / samples.length);
  }

  double _getAdaptiveSilenceTimeout() {
    double timeout = _currentMinSilenceDuration;

    // --- 能量趋势分析（双超时策略核心） ---
    if (_recentEnergyLevels.length >= 8) {
      final recent =
          _recentEnergyLevels.sublist(_recentEnergyLevels.length - 8);
      double first4Avg = 0, last4Avg = 0;
      for (int i = 0; i < 4; i++) {
        first4Avg += recent[i];
      }
      for (int i = 4; i < 8; i++) {
        last4Avg += recent[i];
      }
      first4Avg /= 4;
      last4Avg /= 4;

      if (first4Avg > 0.001) {
        final decayRatio = last4Avg / first4Avg;
        if (decayRatio < 0.5) {
          // 能量明显衰减 → 快速轨道：语音可能结束
          timeout *= 0.5;
        } else if (decayRatio < 0.75) {
          // 中度衰减 → 略快轨道
          timeout *= 0.7;
        } else if (decayRatio > 1.2) {
          // 能量上升 → 稳定轨道：话还没说完
          timeout *= 1.3;
        }
      }
    }

    // --- 说话时长因子 ---
    if (_currentSpeechSegmentDurationMs > 10000) {
      timeout *= 1.2;
    } else if (_currentSpeechSegmentDurationMs > 0 &&
        _currentSpeechSegmentDurationMs < 2000) {
      timeout *= 0.8;
    }

    // --- 说话模式因子 ---
    if (_recentSpeechSegmentDurations.isNotEmpty) {
      double total = 0;
      for (final d in _recentSpeechSegmentDurations) {
        total += d;
      }
      final avgDuration = total / _recentSpeechSegmentDurations.length;
      if (avgDuration < 1.5) {
        timeout *= 1.3;
      } else if (avgDuration > 5.0) {
        timeout *= 0.9;
      }
    }

    return timeout.clamp(0.5, 5.0);
  }

  void _updateNoiseFloor(Float32List samples) {
    if (_isSpeechDetected) return;

    final energy = _calculateRmsEnergy(samples);
    if (energy <= 0) return;

    if (!_noiseFloorInitialized) {
      _ambientNoiseFloor = energy;
      _noiseFloorInitialized = true;
    } else {
      _ambientNoiseFloor = _ambientNoiseFloor * 0.98 + energy * 0.02;
    }
  }

  static double _mapNoiseFloorToThreshold(double noiseFloor) {
    if (noiseFloor < 0.0005) {
      return 0.15 + (noiseFloor / 0.0005) * 0.05;
    }
    if (noiseFloor < 0.001) {
      return 0.20 + ((noiseFloor - 0.0005) / 0.0005) * 0.05;
    }
    if (noiseFloor < 0.002) {
      return 0.25 + ((noiseFloor - 0.001) / 0.001) * 0.05;
    }
    if (noiseFloor < 0.004) {
      return 0.30 + ((noiseFloor - 0.002) / 0.002) * 0.05;
    }
    if (noiseFloor < 0.006) {
      return 0.35 + ((noiseFloor - 0.004) / 0.002) * 0.05;
    }
    if (noiseFloor < 0.01) {
      return 0.40 + ((noiseFloor - 0.006) / 0.004) * 0.10;
    }
    if (noiseFloor < 0.02) {
      return 0.50 + ((noiseFloor - 0.01) / 0.01) * 0.10;
    }
    return 0.60;
  }

  void setVadMode(VadMode mode) {
    if (_vadMode == mode) return;
    _vadMode = mode;
    _syncThreshold();
  }

  Future<void> _syncThreshold() async {
    double target;
    if (_vadMode == VadMode.tts) {
      target =
          (_lastComputedIdealThreshold - _ttsThresholdOffset).clamp(0.1, 0.3);
    } else {
      target = _lastComputedIdealThreshold;
    }
    if ((target - _currentThreshold).abs() > _thresholdAdjustDelta) {
      await updateVadThresholdAsync(target);
    }
  }

  void _rebuildNoiseFloor() {
    _ambientNoiseFloor = 0;
    _noiseFloorInitialized = false;
    _lastComputedIdealThreshold = 0.5;
    _vadMode = VadMode.normal;
  }

  Future<void> _autoAdjustThreshold() async {
    if (!_noiseFloorInitialized) return;
    if (_isSpeechDetected) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastVadRecreateMs < _vadRecreateCooldownMs) return;

    final ideal = _mapNoiseFloorToThreshold(_ambientNoiseFloor);
    _lastComputedIdealThreshold = ideal;

    await _syncThreshold();
  }

  int _feedVadCount = 0;

  void _feedVadWindow(Float32List window) {
    _vad!.acceptWaveform(window);

    // 计算并记录能量
    final energy = _calculateRmsEnergy(window);
    _recentEnergyLevels.add(energy);
    while (_recentEnergyLevels.length > _energyWindowSize) {
      _recentEnergyLevels.removeAt(0);
    }

    _recentAudioWindows.add(window);
    while (_recentAudioWindows.length > _recentAudioWindowsMax) {
      _recentAudioWindows.removeAt(0);
    }

    if (!_audioChunkController.isClosed) {
      _audioChunkController.add(window);
    }

    final isDetected = _vad!.isDetected();

    // 环境噪声采样（仅在静音时）
    if (!isDetected && !_isSpeechDetected) {
      _updateNoiseFloor(window);
    }

    if (isDetected && !_isSpeechDetected) {
      _isSpeechDetected = true;
      _ringBuffer.clear();
      // 开始计时当前说话段
      _speechSegmentStopwatch.reset();
      _speechSegmentStopwatch.start();
      _currentSpeechSegmentDurationMs = 0;

      // 用户开始说话，启动最大录音时长定时器
      _maxRecordingTimer?.cancel();
      _maxRecordingTimer = Timer(
        Duration(milliseconds: _maxRecordingDurationMs),
        _onMaxRecordingTimeout,
      );

      if (!_vadEventController.isClosed) {
        _vadEventController.add(VadEvent.speechStart);
      }
    }

    if (_isSpeechDetected && isDetected) {
      _currentSpeechSegmentDurationMs =
          _speechSegmentStopwatch.elapsedMilliseconds;
    }

    while (!_vad!.isEmpty()) {
      final segment = _vad!.front();
      _vad!.pop();
      _audioBuffer.add(Float32List.fromList(segment.samples));
      if (!_vadEventController.isClosed) {
        _vadEventController.add(VadEvent.speechEnd);
      }
      _isSpeechDetected = false;

      // 记录本次说话段时长
      _recordSpeechSegmentDuration();

      _maxRecordingTimer?.cancel();
      _noSpeechTimer?.cancel();
      _noSpeechTimer = null;

      final audioToRecognize = List<Float32List>.from(_audioBuffer);
      _audioBuffer.clear();
      _recognizeBufferedAudio(audioToRecognize);
    }

    if (_isSpeechDetected && !isDetected) {
      if (_noSpeechTimer == null || !_noSpeechTimer!.isActive) {
        final adaptiveTimeout = _getAdaptiveSilenceTimeout();
        _noSpeechTimer = Timer(
          Duration(milliseconds: (adaptiveTimeout * 1000).round()),
          _onNoSpeechTimeout,
        );
      }
    } else if (_isSpeechDetected && isDetected) {
      _noSpeechTimer?.cancel();
      _noSpeechTimer = null;
    }

    // 定期自动调整VAD阈值
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastAutoThresholdCheckMs > _autoThresholdCheckIntervalMs) {
      _lastAutoThresholdCheckMs = nowMs;
      _autoAdjustThreshold();
    }
  }

  void _recordSpeechSegmentDuration() {
    if (_speechSegmentStopwatch.isRunning) {
      _speechSegmentStopwatch.stop();
      final durationSec = _speechSegmentStopwatch.elapsedMilliseconds / 1000.0;
      _recentSpeechSegmentDurations.add(durationSec);
      while (_recentSpeechSegmentDurations.length > _maxRecentDurations) {
        _recentSpeechSegmentDurations.removeAt(0);
      }
    }
    _currentSpeechSegmentDurationMs = 0;
  }

  Future<void> _recognizeBufferedAudio(List<Float32List> audioChunks) async {
    if (_recognizer == null || audioChunks.isEmpty) return;

    int totalSamples = 0;
    for (final chunk in audioChunks) {
      totalSamples += chunk.length;
    }

    final allSamples = Float32List(totalSamples);
    int offset = 0;
    for (final chunk in audioChunks) {
      allSamples.setRange(offset, offset + chunk.length, chunk);
      offset += chunk.length;
    }

    try {
      final stream = _recognizer!.createStream();
      stream.acceptWaveform(samples: allSamples, sampleRate: 16000);
      _recognizer!.decode(stream);
      final result = _recognizer!.getResult(stream);
      final text = result.text.trim();

      if (!_asrResultController.isClosed) {
        _asrResultController.add(text);
      }
      stream.free();
    } catch (e) {
      debugPrint('ASR 识别失败: $e');
      if (!_asrResultController.isClosed) {
        _asrResultController.add('');
      }
    }
  }

  Future<String> recognizeFile(String audioFilePath) async {
    if (_recognizer == null) {
      throw Exception('ASR 未初始化');
    }

    final stream = _recognizer!.createStream();
    final bytes = await _readWavFile(audioFilePath);
    if (bytes != null) {
      stream.acceptWaveform(samples: bytes, sampleRate: 16000);
    }
    _recognizer!.decode(stream);
    final result = _recognizer!.getResult(stream);
    stream.free();
    return result.text.trim();
  }

  Future<Float32List?> _readWavFile(String path) async {
    try {
      final raw = await File(path).readAsBytes();
      if (raw.length < 44) return null;
      const dataOffset = 44;
      final numSamples = (raw.length - dataOffset) ~/ 2;
      final samples = Float32List(numSamples);
      for (var i = 0; i < numSamples; i++) {
        final int16 =
            (raw[dataOffset + i * 2 + 1] << 8) | raw[dataOffset + i * 2];
        samples[i] = int16.toSigned(16) / 32768.0;
      }
      return samples;
    } catch (e) {
      debugPrint('读取 WAV 文件失败: $e');
      return null;
    }
  }

  Future<void> stopListening() async {
    _isListening = false;
    _speechSegmentStopwatch.stop();
    _speechSegmentStopwatch.reset();
    _currentSpeechSegmentDurationMs = 0;
    _maxRecordingTimer?.cancel();
    _maxRecordingTimer = null;
    _noSpeechTimer?.cancel();
    _noSpeechTimer = null;

    if (_vad != null) {
      _vad!.flush();
      while (!_vad!.isEmpty()) {
        final segment = _vad!.front();
        _vad!.pop();
        _audioBuffer.add(Float32List.fromList(segment.samples));
      }
    }

    if (_audioBuffer.isNotEmpty) {
      final audioToRecognize = List<Float32List>.from(_audioBuffer);
      _audioBuffer.clear();
      _recognizeBufferedAudio(audioToRecognize);
    }

    debugPrint('VAD+ASR 停止监听（AEC录音器保持运行）');
  }

  Future<void> stopAecRecorder() async {
    if (_isListening) {
      await stopListening();
    }
    await _aecRecorder.stop();
  }

  void updateVadThreshold(double threshold) {
    debugPrint('VAD 阈值调整请求: $threshold (需要重建 VAD 实例，暂不实现)');
  }

  Future<bool> forceReinitialize(
      {double minSilenceDuration = 1.5, String? language}) async {
    final targetLanguage = language ?? _currentLanguageCode;
    debugPrint(
        'VAD强制重新初始化: minSilenceDuration=$minSilenceDuration, language=$targetLanguage');
    if (_isListening) {
      await stopListening();
    }
    _vad?.free();
    _vad = null;
    _recognizer?.free();
    _recognizer = null;
    _isInitialized = false;
    return initialize(
        minSilenceDuration: minSilenceDuration, language: targetLanguage);
  }

  Future<bool> switchLanguage(String code) async {
    debugPrint('ASR 语言切换请求: $_currentLanguageCode -> $code');
    if (code == _currentLanguageCode) return true;
    final previousLang = _currentLanguageCode;
    final success = await forceReinitialize(
      minSilenceDuration: _currentMinSilenceDuration,
      language: code,
    );
    if (!success) {
      debugPrint('ASR 语言切换失败，回退到 $previousLang');
      await forceReinitialize(
        minSilenceDuration: _currentMinSilenceDuration,
        language: previousLang,
      );
      return false;
    }
    return true;
  }

  Future<bool> recreateVadInstance({required double threshold}) async {
    if (_vad == null) return false;
    try {
      _vad!.free();
      _vad = null;
      final vadModelPath = await _modelManager.sileroVadModelPath;
      final vadConfig = sherpa.VadModelConfig(
        sileroVad: sherpa.SileroVadModelConfig(
          model: vadModelPath,
          threshold: threshold,
          minSilenceDuration: _currentMinSilenceDuration,
          minSpeechDuration: 0.5,
          windowSize: 512,
          maxSpeechDuration: (_maxRecordingDurationMs / 1000).toDouble(),
        ),
        numThreads: 1,
        debug: false,
      );
      _vad = sherpa.VoiceActivityDetector(
        config: vadConfig,
        bufferSizeInSeconds: 60,
      );
      _isSpeechDetected = false;
      _vad?.reset();
      _lastVadRecreateMs = DateTime.now().millisecondsSinceEpoch;
      debugPrint(
          'VAD实例重建成功: threshold=$threshold, minSilenceDuration=$_currentMinSilenceDuration');
      return true;
    } catch (e) {
      debugPrint('VAD实例重建失败: $e，尝试回退重建');
      try {
        final vadModelPath = await _modelManager.sileroVadModelPath;
        final fallbackConfig = sherpa.VadModelConfig(
          sileroVad: sherpa.SileroVadModelConfig(
            model: vadModelPath,
            threshold: 0.5,
            minSilenceDuration: _currentMinSilenceDuration,
            minSpeechDuration: 0.5,
            windowSize: 512,
            maxSpeechDuration: (_maxRecordingDurationMs / 1000).toDouble(),
          ),
          numThreads: 1,
          debug: false,
        );
        _vad = sherpa.VoiceActivityDetector(
          config: fallbackConfig,
          bufferSizeInSeconds: 60,
        );
        _isSpeechDetected = false;
        _lastVadRecreateMs = DateTime.now().millisecondsSinceEpoch;
        debugPrint('VAD实例回退重建成功: threshold=0.5');
      } catch (e2) {
        debugPrint('VAD实例回退重建也失败: $e2');
      }
      return false;
    }
  }

  Future<bool> updateVadThresholdAsync(double threshold) async {
    debugPrint('VAD 阈值调整请求: $threshold');
    if (!_isInitialized || _vad == null) return false;
    if (threshold == _currentThreshold) return true;
    final success = await recreateVadInstance(threshold: threshold);
    if (success) {
      _currentThreshold = threshold;
    }
    return success;
  }

  void _onMaxRecordingTimeout() {
    if (!_isListening) return;
    debugPrint('VAD+ASR 最大录音时长到期，强制结束录音');
    stopListening();
  }

  void _onNoSpeechTimeout() {
    if (!_isListening || !_isSpeechDetected) return;
    debugPrint('VAD+ASR 检测到说话结束（无语音超时）');
    _isSpeechDetected = false;

    _recordSpeechSegmentDuration();

    _maxRecordingTimer?.cancel();
    _maxRecordingTimer = null;
    _noSpeechTimer = null;

    if (_vad != null) {
      _vad!.flush();
      while (!_vad!.isEmpty()) {
        final segment = _vad!.front();
        _vad!.pop();
        _audioBuffer.add(Float32List.fromList(segment.samples));
      }
    }

    if (!_vadEventController.isClosed) {
      _vadEventController.add(VadEvent.speechEnd);
    }

    if (_audioBuffer.isNotEmpty) {
      final audioToRecognize = List<Float32List>.from(_audioBuffer);
      _audioBuffer.clear();
      _recognizeBufferedAudio(audioToRecognize);
    }
  }

  void dispose() {
    _isListening = false;
    _maxRecordingTimer?.cancel();
    _noSpeechTimer?.cancel();
    _vadEventController.close();
    _asrResultController.close();
    _audioChunkController.close();
    _aecRecorder.dispose();
    _vad?.free();
    _recognizer?.free();
  }
}
