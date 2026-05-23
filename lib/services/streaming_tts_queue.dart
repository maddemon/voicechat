import 'dart:async';

import 'package:flutter/foundation.dart';

import '../utils/tts_text_filter.dart';
import 'tts_service.dart';

class StreamingTtsQueue {
  final TtsService _tts;
  final List<String> _pendingSentences = [];
  bool _isSpeaking = false;
  bool _isStopped = false;
  bool _isFlushed = false;
  String _buffer = '';
  int _spokenCharCount = 0;

  static final RegExp _sentenceEnd = RegExp(r'[。！？；\n]');

  void Function()? onAllComplete;

  StreamingTtsQueue({required TtsService tts}) : _tts = tts;

  int get spokenCharCount => _spokenCharCount;

  void onTtsComplete() {
    _isSpeaking = false;
    _speakNext();
  }

  void onTtsError(String error) {
    debugPrint('StreamingTtsQueue TTS error: $error');
    _isSpeaking = false;
    _speakNext();
  }

  void onNewText(String newText) {
    if (_isStopped) return;
    _buffer += newText;
    _extractAndEnqueueSentences();
  }

  void _extractAndEnqueueSentences() {
    while (true) {
      final match = _sentenceEnd.firstMatch(_buffer);
      if (match == null) break;
      final endPos = match.end;
      final sentence = _buffer.substring(0, endPos).trim();
      _buffer = _buffer.substring(endPos);
      if (sentence.isNotEmpty) {
        final filtered = TtsTextFilter.filterForTts(sentence);
        if (filtered.isNotEmpty) {
          _pendingSentences.add(filtered);
        }
      }
    }
    _speakNext();
  }

  void flushRemainder() {
    if (_isStopped) return;
    if (_buffer.trim().isNotEmpty) {
      final filtered = TtsTextFilter.filterForTts(_buffer.trim());
      if (filtered.isNotEmpty) {
        _pendingSentences.add(filtered);
      }
      _buffer = '';
    }
    _isFlushed = true;
    _speakNext();
  }

  void _speakNext() {
    if (_isSpeaking || _isStopped) return;
    if (_pendingSentences.isEmpty) {
      if (_isFlushed) {
        _isFlushed = false;
        onAllComplete?.call();
      }
      return;
    }
    final sentence = _pendingSentences.removeAt(0);
    _isSpeaking = true;
    _spokenCharCount += sentence.length;
    _tts.speak(sentence).catchError((e) {
      debugPrint('StreamingTtsQueue speak error: $e');
      _isSpeaking = false;
      _speakNext();
    });
  }

  Future<void> stop() async {
    _isStopped = true;
    _isFlushed = false;
    _pendingSentences.clear();
    _buffer = '';
    _isSpeaking = false;
    await _tts.stop();
  }

  void reset() {
    _pendingSentences.clear();
    _buffer = '';
    _isSpeaking = false;
    _isStopped = false;
    _isFlushed = false;
    _spokenCharCount = 0;
  }

  bool get isActive => _isSpeaking || _pendingSentences.isNotEmpty;

  bool get isSpeaking => _isSpeaking;
}
