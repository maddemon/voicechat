import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

enum RecordingState { idle, recording }

class RecordingProvider extends ChangeNotifier {
  final AudioRecorder _recorder = AudioRecorder();
  RecordingState _state = RecordingState.idle;
  String? _audioFilePath;
  double _currentAmplitude = 0.0;
  bool _isCancelling = false;
  Timer? _amplitudeTimer;

  RecordingState get state => _state;
  String? get audioFilePath => _audioFilePath;
  bool get isRecording => _state == RecordingState.recording;
  double get currentAmplitude => _currentAmplitude;
  bool get isCancelling => _isCancelling;

  Future<bool> startRecording() async {
    if (_state == RecordingState.recording) return false;

    try {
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
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('录音启动失败: $e');
      _audioFilePath = null;
      return false;
    }
  }

  Future<String?> stopRecording() async {
    if (_state != RecordingState.recording) return null;

    try {
      _stopAmplitudeMonitoring();
      final path = await _recorder.stop();
      _state = RecordingState.idle;
      _isCancelling = false;
      _currentAmplitude = 0.0;
      _audioFilePath = path;
      notifyListeners();
      return path;
    } catch (e) {
      debugPrint('录音停止失败: $e');
      _state = RecordingState.idle;
      _isCancelling = false;
      _currentAmplitude = 0.0;
      _audioFilePath = null;
      notifyListeners();
      return null;
    }
  }

  Future<void> cancelRecording() async {
    _stopAmplitudeMonitoring();
    if (_state == RecordingState.recording) {
      _recorder.cancel();
    }
    _state = RecordingState.idle;
    _isCancelling = false;
    _currentAmplitude = 0.0;
    if (_audioFilePath != null) {
      try {
        await File(_audioFilePath!).delete();
      } catch (_) {
        // 临时文件删除失败可忽略
      }
    }
    _audioFilePath = null;
    notifyListeners();
  }

  void setCancelling(bool value) {
    if (_isCancelling != value) {
      _isCancelling = value;
      notifyListeners();
    }
  }

  void _startAmplitudeMonitoring() {
    _amplitudeTimer = Timer.periodic(const Duration(milliseconds: 100), (_) async {
      try {
        final amplitude = await _recorder.getAmplitude();
        _currentAmplitude = amplitude.current;
        notifyListeners();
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
    _recorder.dispose();
    super.dispose();
  }
}