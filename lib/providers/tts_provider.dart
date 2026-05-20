import 'package:flutter/foundation.dart';
import '../services/tts_service.dart';

enum TtsState { idle, speaking }

class TtsProvider extends ChangeNotifier {
  final TtsService _tts = TtsService();
  TtsState _state = TtsState.idle;
  double _speed = 0.5;

  VoidCallback? onCompleteCallback;

  TtsState get state => _state;
  bool get isSpeaking => _state == TtsState.speaking;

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

  Future<void> setSpeed(double speed) async {
    _speed = speed;
    await _tts.setSpeed(speed);
  }

  Future<void> speak(String text) async {
    if (text.isEmpty) return;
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
