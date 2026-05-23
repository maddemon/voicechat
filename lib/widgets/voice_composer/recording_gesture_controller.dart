import 'package:flutter/material.dart';

import '../../providers/recording_provider.dart';

class RecordingGestureController {
  static const double _cancelThreshold = -80.0;

  final RecordingProvider _provider;
  final Future<void> Function() onVoiceStart;
  final VoidCallback onVoiceEnd;
  final bool isStreaming;

  RecordingGestureController({
    required RecordingProvider provider,
    required this.onVoiceStart,
    required this.onVoiceEnd,
    this.isStreaming = false,
  }) : _provider = provider;

  void onLongPressStart(LongPressStartDetails details) async {
    if (isStreaming) return;
    await onVoiceStart();
  }

  void onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (_provider.isRecording) {
      _provider.setCancelling(
        details.localOffsetFromOrigin.dy < _cancelThreshold,
      );
    }
  }

  void onLongPressEnd(LongPressEndDetails details) {
    if (!_provider.isRecording) return;
    if (_provider.isCancelling) {
      _provider.cancelRecording();
    } else {
      onVoiceEnd();
    }
    _provider.setCancelling(false);
  }
}
