import 'dart:async';

import 'package:flutter/foundation.dart';

class BargeInDetectionService {
  static const int _confirmationWindowMs = 200;
  static const double _defaultEnergyThreshold = 0.001;
  static const double _defaultSpeechRatioThreshold = 0.2;

  final double energyThreshold;
  final double speechRatioThreshold;

  final StreamController<bool> _confirmationController =
      StreamController<bool>.broadcast();

  Stream<bool> get confirmationStream => _confirmationController.stream;

  final List<Float32List> _windowBuffer = [];
  int _speechFrameCount = 0;
  int _totalFrameCount = 0;
  double _totalEnergy = 0.0;
  Timer? _confirmationTimer;
  bool _isDetecting = false;

  BargeInDetectionService({
    this.energyThreshold = _defaultEnergyThreshold,
    this.speechRatioThreshold = _defaultSpeechRatioThreshold,
  });

  void startDetection(Float32List initialChunk) {
    if (_isDetecting) return;
    _isDetecting = true;
    _windowBuffer.clear();
    _speechFrameCount = 0;
    _totalFrameCount = 0;
    _totalEnergy = 0.0;

    _processChunk(initialChunk);

    _confirmationTimer?.cancel();
    _confirmationTimer = Timer(
      const Duration(milliseconds: _confirmationWindowMs),
      _onConfirmationTimeout,
    );
  }

  void feedAudioChunk(Float32List chunk) {
    if (!_isDetecting) return;
    _processChunk(chunk);
  }

  void _processChunk(Float32List chunk) {
    _windowBuffer.add(chunk);
    _totalFrameCount++;

    double energy = 0.0;
    for (final sample in chunk) {
      energy += sample * sample;
    }
    final avgEnergy = energy / chunk.length;

    if (avgEnergy > energyThreshold) {
      _speechFrameCount++;
    }
    _totalEnergy += avgEnergy;
  }

  void _onConfirmationTimeout() {
    if (!_isDetecting) return;
    _isDetecting = false;

    final speechRatio =
        _totalFrameCount > 0 ? _speechFrameCount / _totalFrameCount : 0.0;
    final avgEnergy =
        _totalFrameCount > 0 ? _totalEnergy / _totalFrameCount : 0.0;

    final confirmed =
        avgEnergy > energyThreshold && speechRatio > speechRatioThreshold;

    debugPrint(
      '[BargeInDetection] 二次确认结果: confirmed=$confirmed, '
      'avgEnergy=${avgEnergy.toStringAsFixed(4)}, '
      'speechRatio=${speechRatio.toStringAsFixed(2)}',
    );

    if (!_confirmationController.isClosed) {
      _confirmationController.add(confirmed);
    }
  }

  void cancelDetection() {
    _isDetecting = false;
    _confirmationTimer?.cancel();
    _confirmationTimer = null;
    _windowBuffer.clear();
  }

  void dispose() {
    _confirmationTimer?.cancel();
    _confirmationController.close();
  }
}
