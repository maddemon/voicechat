import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../providers/amplitude_bridge.dart';
import '../../providers/recording_provider.dart';
import '../../providers/voice_chat_orchestrator.dart';
import '../../widgets/recording_indicator_bar.dart';
import '../../widgets/voice_composer.dart';

class ChatComposer extends StatefulWidget {
  final TextEditingController textController;
  final FocusNode focusNode;
  final bool isStreaming;
  final GlobalKey composorKey;
  final ValueChanged<bool> onMaximizeChanged;
  final Function(String) onSend;
  final VoidCallback onStop;
  final VoidCallback onVoiceStart;
  final VoidCallback onVoiceEnd;
  final bool deepThinkingEnabled;
  final ValueChanged<bool> onDeepThinkingChanged;
  final bool supportsMultimodal;
  final VoidCallback? onCameraCapture;
  final VoidCallback? onImagePicker;
  final VoidCallback? onFilePicker;

  const ChatComposer({
    super.key,
    required this.textController,
    required this.focusNode,
    required this.isStreaming,
    required this.composorKey,
    required this.onMaximizeChanged,
    required this.onSend,
    required this.onStop,
    required this.onVoiceStart,
    required this.onVoiceEnd,
    required this.deepThinkingEnabled,
    required this.onDeepThinkingChanged,
    this.supportsMultimodal = false,
    this.onCameraCapture,
    this.onImagePicker,
    this.onFilePicker,
  });

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  bool _isComposerMaximized = false;
  RecordingIndicatorState _indicatorState = RecordingIndicatorState.hidden;
  final AmplitudeBridge _amplitudeBridge = AmplitudeBridge();
  StreamSubscription? _invalidSpeechSub;
  StreamSubscription? _cancelSub;
  Timer? _autoHideTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initAmplitudeBridge();
      _listenToCancelEvents();
      _listenToInvalidSpeech();
    });
  }

  void _initAmplitudeBridge() {
    if (!mounted) return;
    final recordingProvider = context.read<RecordingProvider>();
    final orchestrator = context.read<VoiceChatOrchestrator>();
    _amplitudeBridge.connectRecordingProvider(recordingProvider);
    _amplitudeBridge.connectVadOrchestrator(orchestrator);
  }

  void _listenToCancelEvents() {
    if (!mounted) return;
    final recordingProvider = context.read<RecordingProvider>();
    _cancelSub = recordingProvider.cancelEvent.listen((_) {
      setState(() {
        _indicatorState = RecordingIndicatorState.cancelling;
      });
      _startAutoHideTimer();
    });
  }

  void _listenToInvalidSpeech() {
    if (!mounted) return;
    final orchestrator = context.read<VoiceChatOrchestrator>();
    _invalidSpeechSub = orchestrator.invalidSpeechNotifier.stream.listen((_) {
      setState(() {
        _indicatorState = RecordingIndicatorState.invalidSpeech;
      });
      _startAutoHideTimer();
    });
  }

  void _startAutoHideTimer() {
    _autoHideTimer?.cancel();
    _autoHideTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() {
          _indicatorState = RecordingIndicatorState.hidden;
        });
      }
    });
  }

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    _invalidSpeechSub?.cancel();
    _cancelSub?.cancel();
    _amplitudeBridge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recordingProvider = context.watch<RecordingProvider>();
    final orchestrator = context.watch<VoiceChatOrchestrator>();
    _syncIndicatorState(recordingProvider, orchestrator);

    final isLongPress = recordingProvider.isRecordingUI;
    final isVadRecording =
        !isLongPress && orchestrator.mode == ConversationMode.recording;
    final hintText = isLongPress
        ? '松开发送，上滑取消'
        : isVadRecording
            ? '录音中'
            : null;

    final indicatorBar = RecordingIndicatorBar(
      amplitudeNotifier: _amplitudeBridge.amplitude,
      state: _indicatorState,
      hint: hintText,
    );

    final composor = VoiceComposer(
      key: widget.composorKey,
      textController: widget.textController,
      focusNode: widget.focusNode,
      isStreaming: widget.isStreaming,
      hintText: '输入消息或按住说话',
      onSend: (text) async {
        widget.onSend(text);
      },
      onStop: widget.onStop,
      onVoiceStart: () async {
        widget.onVoiceStart();
      },
      onVoiceEnd: () async {
        widget.onVoiceEnd();
      },
      onMaximizeChanged: (maximized) {
        setState(() {
          _isComposerMaximized = maximized;
          widget.onMaximizeChanged(maximized);
        });
      },
      deepThinkingEnabled: widget.deepThinkingEnabled,
      onDeepThinkingChanged: widget.onDeepThinkingChanged,
      supportsMultimodal: widget.supportsMultimodal,
      onCameraCapture: widget.onCameraCapture,
      onImagePicker: widget.onImagePicker,
      onFilePicker: widget.onFilePicker,
    );

    final column = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        indicatorBar,
        composor,
      ],
    );

    if (_isComposerMaximized) {
      return Expanded(child: column);
    }
    return column;
  }

  void _syncIndicatorState(
      RecordingProvider recordingProvider, VoiceChatOrchestrator orchestrator) {
    if (_indicatorState == RecordingIndicatorState.cancelling ||
        _indicatorState == RecordingIndicatorState.invalidSpeech) {
      return;
    }

    RecordingIndicatorState newState;
    if (recordingProvider.isCancelling) {
      newState = RecordingIndicatorState.cancelling;
    } else if (recordingProvider.isRecordingUI) {
      newState = RecordingIndicatorState.recording;
    } else if (orchestrator.mode == ConversationMode.recording) {
      newState = RecordingIndicatorState.recording;
    } else {
      newState = RecordingIndicatorState.hidden;
    }

    if (newState != _indicatorState) {
      _indicatorState = newState;
      if (newState == RecordingIndicatorState.cancelling) {
        HapticFeedback.lightImpact();
      }
    }
  }
}
