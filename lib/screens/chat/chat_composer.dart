import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/recording_provider.dart';
import '../../providers/input_mode_provider.dart';
import '../../widgets/voice_composer.dart';
import '../../widgets/voice_recording_overlay.dart';

/// ChatScreen 底部的输入区域
/// 包含 VoiceComposer 和录音遮罩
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
  });

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  bool _isComposerMaximized = false;

  void _syncInputMode(bool isVoiceMode) {
    final inputModeProvider = context.read<InputModeProvider>();
    if (isVoiceMode && inputModeProvider.isKeyboardMode) {
      inputModeProvider.switchToVoice();
    } else if (!isVoiceMode && inputModeProvider.isVoiceMode) {
      inputModeProvider.switchToKeyboard();
    }
  }

  @override
  Widget build(BuildContext context) {
    final inputModeProvider = context.watch<InputModeProvider>();
    final composor = Stack(
      clipBehavior: Clip.none,
      children: [
        VoiceComposer(
          key: widget.composorKey,
          textController: widget.textController,
          focusNode: widget.focusNode,
          isStreaming: widget.isStreaming,
          hintText: '输入消息或按住说话',
          onSend: (text) async {
            _syncInputMode(false);
            widget.onSend(text);
          },
          onStop: widget.onStop,
          onVoiceStart: () async {
            _syncInputMode(true);
            widget.onVoiceStart();
          },
          onVoiceEnd: () async {
            _syncInputMode(false);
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
          initialVoiceMode: inputModeProvider.isVoiceMode,
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Consumer<RecordingProvider>(
            builder: (context, recordingProvider, _) {
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                reverseDuration: const Duration(milliseconds: 100),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: recordingProvider.isRecordingUI
                    ? const KeyedSubtree(
                        key: ValueKey('overlay'),
                        child: VoiceRecordingOverlay(),
                      )
                    : const KeyedSubtree(
                        key: ValueKey('empty'),
                        child: SizedBox.shrink(),
                      ),
              );
            },
          ),
        ),
      ],
    );

    if (_isComposerMaximized) {
      return Expanded(child: composor);
    }
    return composor;
  }
}
