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

  RecordingState get state => _state;
  String? get audioFilePath => _audioFilePath;
  bool get isRecording => _state == RecordingState.recording;
  double get currentAmplitude => amplitudeNotifier.value;
  bool get isCancelling => _isCancelling;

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
            // 权限已授予，但不自动开始录音
            // 用户需要再次按住才会开始
            debugPrint('麦克风权限已授予，用户需再次按住开始录音');
            _isStarting = false;
            return false;
          }
          debugPrint('麦克风权限未授予');
          _isStarting = false;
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
      notifyListeners();
      return false;
    }
  }

  Future<String?> stopRecording() async {
    _isStarting = false; // 取消任何待处理的启动
    if (_state != RecordingState.recording) return null;

    try {
      _stopAmplitudeMonitoring();
      final path = await _recorder.stop();
      _state = RecordingState.idle;
      _isCancelling = false;
      amplitudeNotifier.value = 0.0;
      _audioFilePath = path;
      notifyListeners();
      return path;
    } catch (e) {
      debugPrint('录音停止失败: $e');
      _state = RecordingState.idle;
      _isCancelling = false;
      amplitudeNotifier.value = 0.0;
      _audioFilePath = null;
      notifyListeners();
      return null;
    }
  }

  Future<void> cancelRecording() async {
    _isStarting = false; // 取消任何待处理的启动
    _stopAmplitudeMonitoring();
    if (_state == RecordingState.recording) {
      _recorder.cancel();
    }
    _state = RecordingState.idle;
    _isCancelling = false;
    amplitudeNotifier.value = 0.0;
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
