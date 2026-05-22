import 'package:flutter/foundation.dart';
import '../services/tts_service.dart';

enum TtsState { idle, speaking }

class TtsProvider extends ChangeNotifier {
  final TtsService _tts = TtsService();
  TtsState _state = TtsState.idle;
  double _speed = 0.5;
  String _currentText = '';

  VoidCallback? onCompleteCallback;

  TtsState get state => _state;
  bool get isSpeaking => _state == TtsState.speaking;
  double get speed => _speed;
  String get currentText => _currentText;

  TtsProvider() {
    _tts.onStart = () {
      _state = TtsState.speaking;
      notifyListeners();
    };
    _tts.onComplete = () {
      _state = TtsState.idle;
      notifyListeners();
      onCompleteCallback?.call();
    };
    _tts.onError = (error) {
      debugPrint('TTS 播放出错: $error');
      _state = TtsState.idle;
      notifyListeners();
    };
  }

  Future<double> adjustSpeed(double delta) async {
    final newSpeed = (_speed + delta).clamp(0.5, 2.0);
    if ((newSpeed - _speed).abs() < 0.01) return _speed;
    _speed = newSpeed;
    await _tts.setSpeed(_speed);
    return _speed;
  }

  Future<void> setSpeed(double speed) async {
    _speed = speed;
    await _tts.setSpeed(speed);
  }

  Future<void> speak(String text) async {
    if (text.isEmpty) return;
    _currentText = text;
    await _tts.setSpeed(_speed);
    await _tts.speak(text);
  }

  Future<void> stop() async {
    await _tts.stop();
    _state = TtsState.idle;
    notifyListeners();
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }
}
