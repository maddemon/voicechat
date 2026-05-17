import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

enum RecordingState { idle, recording }

class RecordingProvider extends ChangeNotifier {
  final AudioRecorder _recorder = AudioRecorder();
  RecordingState _state = RecordingState.idle;
  String? _audioFilePath;

  RecordingState get state => _state;
  String? get audioFilePath => _audioFilePath;
  bool get isRecording => _state == RecordingState.recording;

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
      final path = await _recorder.stop();
      _state = RecordingState.idle;
      _audioFilePath = path;
      notifyListeners();
      return path;
    } catch (e) {
      debugPrint('录音停止失败: $e');
      _state = RecordingState.idle;
      _audioFilePath = null;
      notifyListeners();
      return null;
    }
  }

  void cancelRecording() {
    if (_state == RecordingState.recording) {
      _recorder.cancel();
    }
    _state = RecordingState.idle;
    if (_audioFilePath != null) {
      File(_audioFilePath!).delete().ignore();
    }
    _audioFilePath = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _recorder.dispose();
    super.dispose();
  }
}

extension _FutureIgnore<T> on Future<T> {
  void ignore() {}
}