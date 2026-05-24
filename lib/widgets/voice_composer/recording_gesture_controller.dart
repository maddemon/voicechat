import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../providers/recording_provider.dart';

class RecordingGestureController {
  static const double _cancelThreshold = -80.0;
  static const Duration _longPressTimeout = Duration(milliseconds: 150);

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

  Map<Type, GestureRecognizerFactory> get gestures => {
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
            duration: _longPressTimeout,
          ),
          (instance) {
            instance
              ..onLongPressStart = _onLongPressStart
              ..onLongPressMoveUpdate = _onLongPressMoveUpdate
              ..onLongPressEnd = _onLongPressEnd;
          },
        ),
      };

  void _onLongPressStart(LongPressStartDetails details) async {
    if (isStreaming) return;
    HapticFeedback.mediumImpact();
    _provider.showRecordingUI();
    await onVoiceStart();
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (_provider.isRecordingUI) {
      _provider.setCancelling(
        details.localOffsetFromOrigin.dy < _cancelThreshold,
      );
    }
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    if (!_provider.isRecordingUI) return;
    if (_provider.isCancelling) {
      _provider.cancelRecording();
    } else {
      onVoiceEnd();
    }
    _provider.setCancelling(false);
  }
}
