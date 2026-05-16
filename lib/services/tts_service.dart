class TtsService {
  bool _isSpeaking = false;

  bool get isSpeaking => _isSpeaking;

  Future<void> speak(String text) async {
    _isSpeaking = true;
    // MVP: TTS will be implemented when flutter_tts is available
    await Future.delayed(const Duration(milliseconds: 100));
    _isSpeaking = false;
  }

  Future<void> stop() async {
    _isSpeaking = false;
  }
}