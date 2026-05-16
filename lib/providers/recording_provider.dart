import 'package:flutter/foundation.dart';

enum RecordingState { idle, recording }

class RecordingProvider extends ChangeNotifier {
  RecordingState _state = RecordingState.idle;
  String? _audioFilePath;

  RecordingState get state => _state;
  String? get audioFilePath => _audioFilePath;
  bool get isRecording => _state == RecordingState.recording;

  Future<bool> startRecording() async {
    _state = RecordingState.recording;
    notifyListeners();
    return true;
  }

  Future<String?> stopRecording() async {
    _state = RecordingState.idle;
    _audioFilePath = null;
    notifyListeners();
    return null;
  }

  void cancelRecording() {
    _state = RecordingState.idle;
    _audioFilePath = null;
    notifyListeners();
  }
}