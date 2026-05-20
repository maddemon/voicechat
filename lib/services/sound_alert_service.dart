import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:audioplayers/audioplayers.dart' as audioplayers;

import '../domain/models/sound_alert_type.dart';

class SoundAlertService {
  final audioplayers.AudioPlayer _player = audioplayers.AudioPlayer();
  bool _isPlaying = false;

  static const Map<SoundAlertType, String> _soundPaths = {
    SoundAlertType.sendSuccess: 'sounds/send_success.wav',
    SoundAlertType.llmStart: 'sounds/llm_start.wav',
    SoundAlertType.llmComplete: 'sounds/llm_complete.wav',
  };

  Future<void> play(SoundAlertType type) async {
    if (_isPlaying) return;
    final path = _soundPaths[type];
    if (path == null) return;

    _isPlaying = true;
    try {
      await _player.play(audioplayers.AssetSource(path));
      await _player.onPlayerComplete.first
          .timeout(const Duration(seconds: 3), onTimeout: () => '');
    } catch (e) {
      debugPrint('[SoundAlert] 音效播放失败: $e');
    } finally {
      _isPlaying = false;
    }
  }

  void dispose() {
    _player.dispose();
  }
}
