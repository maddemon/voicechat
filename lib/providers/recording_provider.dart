import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

enum RecordingState { idle, recording }

class RecordingProvider extends ChangeNotifier {
  final AudioRecorder _recorder = AudioRecorder();
  RecordingState _state = RecordingState.idle;
  String? _audioFilePath;
  final ValueNotifier<double> amplitudeNotifier = ValueNotifier<double>(0.0);
  bool _isCancelling = false;
  Timer? _amplitudeTimer;
  bool _isStarting = false;
  bool _isRecordingUI = false;

  RecordingState get state => _state;
  String? get audioFilePath => _audioFilePath;
  bool get isRecording => _state == RecordingState.recording;
  bool get isRecordingUI => _isRecordingUI;
  double get currentAmplitude => amplitudeNotifier.value;
  bool get isCancelling => _isCancelling;

  void showRecordingUI() {
    _isRecordingUI = true;
    amplitudeNotifier.value = -20.0;
    notifyListeners();
  }

  void hideRecordingUI() {
    _isRecordingUI = false;
    notifyListeners();
  }

  Future<bool> startRecording() async {
    if (_state == RecordingState.recording || _isStarting) return false;

    _isStarting = true;

    try {
      // 检查并请求麦克风权限
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        final status = await Permission.microphone.status;
        if (!status.isGranted) {
          final result = await Permission.microphone.request();
          if (!_isStarting) {
            debugPrint('录音启动被取消（权限请求期间）');
            return false;
          }
          if (result.isGranted) {
            debugPrint('麦克风权限已授予，用户需再次按住开始录音');
            _isStarting = false;
            _isRecordingUI = false;
            notifyListeners();
            return false;
          }
          debugPrint('麦克风权限未授予');
          _isStarting = false;
          _isRecordingUI = false;
          notifyListeners();
          return false;
        }
      }

      // 再次检查启动是否被取消
      if (!_isStarting) {
        debugPrint('录音启动被取消');
        return false;
      }

      final dir = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      _audioFilePath = '${dir.path}/recording_$timestamp.wav';

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          numChannels: 1,
          sampleRate: 16000,
        ),
        path: _audioFilePath!,
      );

      _state = RecordingState.recording;
      _isCancelling = false;
      _startAmplitudeMonitoring();
      _isStarting = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('录音启动失败: $e');
      _state = RecordingState.idle;
      _audioFilePath = null;
      _isStarting = false;
      _isRecordingUI = false;
      notifyListeners();
      return false;
    }
  }

  Future<String?> stopRecording() async {
    _isStarting = false;
    if (_state != RecordingState.recording) {
      _isRecordingUI = false;
      notifyListeners();
      return null;
    }

    _stopAmplitudeMonitoring();
    _state = RecordingState.idle;
    _isCancelling = false;
    _isRecordingUI = false;
    amplitudeNotifier.value = 0.0;
    notifyListeners();

    try {
      final path = await _recorder.stop();
      _audioFilePath = path;
      return path;
    } catch (e) {
      debugPrint('录音停止失败: $e');
      _audioFilePath = null;
      return null;
    }
  }

  Future<void> cancelRecording() async {
    _isStarting = false;
    _stopAmplitudeMonitoring();
    _state = RecordingState.idle;
    _isCancelling = false;
    _isRecordingUI = false;
    amplitudeNotifier.value = 0.0;
    notifyListeners();

    if (_audioFilePath != null) {
      try {
        await _recorder.cancel();
      } catch (_) {}
      try {
        await File(_audioFilePath!).delete();
      } catch (_) {}
    }
    _audioFilePath = null;
  }

  void setCancelling(bool value) {
    if (_isCancelling != value) {
      _isCancelling = value;
      notifyListeners();
    }
  }

  void _startAmplitudeMonitoring() {
    _amplitudeTimer =
        Timer.periodic(const Duration(milliseconds: 100), (_) async {
      try {
        final amplitude = await _recorder.getAmplitude();
        amplitudeNotifier.value = amplitude.current;
      } catch (_) {}
    });
  }

  void _stopAmplitudeMonitoring() {
    _amplitudeTimer?.cancel();
    _amplitudeTimer = null;
  }

  @override
  void dispose() {
    _amplitudeTimer?.cancel();
    amplitudeNotifier.dispose();
    _recorder.dispose();
    super.dispose();
  }
}
