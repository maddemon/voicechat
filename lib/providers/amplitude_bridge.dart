import 'package:flutter/foundation.dart';

import 'recording_provider.dart';
import 'voice_chat_orchestrator.dart';

class AmplitudeBridge {
  final ValueNotifier<double> amplitude = ValueNotifier<double>(0.0);

  RecordingProvider? _recordingProvider;
  VoiceChatOrchestrator? _orchestrator;
  VoidCallback? _recordingListener;
  VoidCallback? _vadListener;

  void connectRecordingProvider(RecordingProvider provider) {
    _recordingProvider = provider;
    _recordingListener = () {
      amplitude.value = provider.amplitudeNotifier.value;
    };
    provider.amplitudeNotifier.addListener(_recordingListener!);
  }

  void connectVadOrchestrator(VoiceChatOrchestrator orchestrator) {
    _orchestrator = orchestrator;
    _vadListener = () {
      amplitude.value = orchestrator.vadAmplitude.value;
    };
    orchestrator.vadAmplitude.addListener(_vadListener!);
  }

  void disconnect() {
    if (_recordingProvider != null && _recordingListener != null) {
      _recordingProvider!.amplitudeNotifier.removeListener(_recordingListener!);
    }
    if (_orchestrator != null && _vadListener != null) {
      _orchestrator!.vadAmplitude.removeListener(_vadListener!);
    }
    _recordingProvider = null;
    _recordingListener = null;
    _orchestrator = null;
    _vadListener = null;
    amplitude.value = 0.0;
  }

  void dispose() {
    disconnect();
    amplitude.dispose();
  }
}
