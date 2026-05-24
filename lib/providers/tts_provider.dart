import 'package:flutter/foundation.dart';
import '../services/streaming_tts_queue.dart';
import '../services/tts_service.dart';

enum TtsState { idle, speaking }

class TtsProvider extends ChangeNotifier {
  final TtsService _tts = TtsService();
  TtsState _state = TtsState.idle;
  double _speed = 1.0;
  String _currentText = '';
  StreamingTtsQueue? _streamingQueue;
  bool _useStreamingQueue = false;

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
      _onTtsComplete();
    };
    _tts.onError = (error) {
      debugPrint('TTS 播放出错: $error');
      _onTtsError(error);
    };
  }

  void _onTtsComplete() {
    debugPrint(
        '[TtsProvider] _onTtsComplete: useStreamingQueue=$_useStreamingQueue, onCompleteCallback=${onCompleteCallback != null}');
    if (_useStreamingQueue && _streamingQueue != null) {
      _streamingQueue!.onTtsComplete();
    } else {
      _state = TtsState.idle;
      notifyListeners();
      onCompleteCallback?.call();
    }
  }

  void _onTtsError(String error) {
    if (_useStreamingQueue && _streamingQueue != null) {
      _streamingQueue!.onTtsError(error);
    } else {
      _state = TtsState.idle;
      notifyListeners();
    }
  }

  StreamingTtsQueue getOrCreateStreamingQueue() {
    _streamingQueue ??= StreamingTtsQueue(tts: _tts)
      ..onAllComplete = () {
        _useStreamingQueue = false;
        _state = TtsState.idle;
        notifyListeners();
        onCompleteCallback?.call();
      };
    return _streamingQueue!;
  }

  void enqueueStreamingText(String newText) {
    _useStreamingQueue = true;
    final queue = getOrCreateStreamingQueue();
    if (_state != TtsState.speaking) {
      _state = TtsState.speaking;
      notifyListeners();
    }
    queue.onNewText(newText);
  }

  void resetStreamingQueue() {
    _streamingQueue?.stop();
    _streamingQueue = null;
    _useStreamingQueue = false;
  }

  void flushStreamingRemainder() {
    _streamingQueue?.flushRemainder();
  }

  int get streamingSpokenCharCount => _streamingQueue?.spokenCharCount ?? 0;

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
    _useStreamingQueue = false;
    _currentText = text;
    await _tts.speak(text);
  }

  Future<void> stop() async {
    await _streamingQueue?.stop();
    _streamingQueue = null;
    _useStreamingQueue = false;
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
