import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/recording_provider.dart';
import 'voice_composer/plus_menu.dart';
import 'voice_composer/recording_gesture_controller.dart';
import 'voice_composer/text_input.dart';
import 'voice_composer/voice_button.dart';

class VoiceComposer extends StatefulWidget {
  final TextEditingController textController;
  final FocusNode focusNode;
  final bool isStreaming;
  final String hintText;
  final Future<void> Function(String) onSend;
  final VoidCallback onStop;
  final Future<void> Function() onVoiceStart;
  final Future<void> Function() onVoiceEnd;
  final ValueChanged<bool>? onMaximizeChanged;
  final bool deepThinkingEnabled;
  final ValueChanged<bool>? onDeepThinkingChanged;
  final bool initialVoiceMode;

  const VoiceComposer({
    super.key,
    required this.textController,
    required this.focusNode,
    required this.isStreaming,
    this.hintText = '输入消息或按住说话',
    required this.onSend,
    required this.onStop,
    required this.onVoiceStart,
    required this.onVoiceEnd,
    this.onMaximizeChanged,
    this.deepThinkingEnabled = false,
    this.onDeepThinkingChanged,
    this.initialVoiceMode = true,
  });

  @override
  State<VoiceComposer> createState() => _VoiceComposerState();
}

class _VoiceComposerState extends State<VoiceComposer>
    with WidgetsBindingObserver {
  bool _searchEnabled = false;
  final int _maxLines = 5;
  final int _defaultLines = 1;
  bool _isMaximized = false;
  late bool _isVoiceMode;
  bool _isTextFieldActive = false;
  double _previousKeyboardHeight = 0;

  @override
  void initState() {
    super.initState();
    _isVoiceMode = widget.initialVoiceMode;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    final keyboardHeight =
        WidgetsBinding.instance.platformDispatcher.views.first.viewInsets.bottom;
    if (_previousKeyboardHeight > 0 && keyboardHeight == 0) {
      _onKeyboardClosed();
    }
    _previousKeyboardHeight = keyboardHeight;
  }

  void _onKeyboardClosed() {
    if (widget.focusNode.hasFocus) {
      widget.focusNode.unfocus();
    }
  }

  void _activateTextField() {
    setState(() {
      _isTextFieldActive = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.focusNode.requestFocus();
    });
  }

  Future<void> _handleSubmitted(String text) async {
    if (text.trim().isNotEmpty) {
      await widget.onSend(text.trim());
      widget.textController.clear();
      setState(() {
        if (_isMaximized) {
          _isMaximized = false;
        }
        _isTextFieldActive = false;
        // 发送后切回语音模式
        _isVoiceMode = true;
      });
      widget.focusNode.unfocus();
    }
  }

  void _showPlusMenu() {
    showModalBottomSheet(
      context: context,
      builder: (context) => PlusMenu(
        searchEnabled: _searchEnabled,
        onSearchChanged: (v) => setState(() => _searchEnabled = v),
        deepThinkingEnabled: widget.deepThinkingEnabled,
        onDeepThinkingChanged: (value) {
          if (widget.onDeepThinkingChanged != null) {
            widget.onDeepThinkingChanged!(value);
          }
        },
      ),
    );
  }

  void _toggleMaximize() {
    widget.focusNode.unfocus();
    setState(() {
      _isMaximized = !_isMaximized;
    });
    widget.onMaximizeChanged?.call(_isMaximized);
  }

  void _toggleInputMode() {
    setState(() {
      _isVoiceMode = !_isVoiceMode;
      if (_isVoiceMode) {
        _isTextFieldActive = false;
        widget.focusNode.unfocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isTextActive = !_isVoiceMode && _isTextFieldActive;

    Widget child = _buildNormalMode();

    if (!isTextActive) {
      final recordingProvider = context.read<RecordingProvider>();
      final gestureController = RecordingGestureController(
        provider: recordingProvider,
        onVoiceStart: widget.onVoiceStart,
        onVoiceEnd: widget.onVoiceEnd,
        isStreaming: widget.isStreaming,
      );
      child = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPressStart: gestureController.onLongPressStart,
        onLongPressMoveUpdate: gestureController.onLongPressMoveUpdate,
        onLongPressEnd: gestureController.onLongPressEnd,
        child: _buildNormalMode(),
      );
    }

    return child;
  }

  Widget _buildNormalMode() {
    final isRecording = context.select<RecordingProvider, bool>(
      (p) => p.isRecording,
    );

    final theme = Theme.of(context);
    final borderColor = theme.colorScheme.outlineVariant;

    return Container(
      padding: isRecording
          ? EdgeInsets.zero
          : EdgeInsets.only(
              bottom: MediaQuery.of(context).padding.bottom,
            ).add(const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0)),
      height: isRecording ? 0 : null,
      child: Stack(
        children: [
          // 层级 1: 语音模式 - 空闲
          Opacity(
            opacity: (!isRecording && _isVoiceMode) ? 1.0 : 0.0,
            child: IgnorePointer(
              ignoring: isRecording || !_isVoiceMode,
              child: VoiceButton(
                isMaximized: _isMaximized,
                onMaximizeChanged: widget.onMaximizeChanged,
                onToggleInputMode: _toggleInputMode,
                onShowPlusMenu: _showPlusMenu,
              ),
            ),
          ),
          // 层级 2: 文字模式 - 空闲
          Opacity(
            opacity: (!isRecording && !_isVoiceMode) ? 1.0 : 0.0,
            child: IgnorePointer(
              ignoring: isRecording || _isVoiceMode,
              child: _isTextFieldActive
                  ? TextInputWidget(
                      theme: theme,
                      borderColor: borderColor,
                      maxLines: _maxLines,
                      defaultLines: _defaultLines,
                      isMaximized: _isMaximized,
                      isStreaming: widget.isStreaming,
                      textController: widget.textController,
                      focusNode: widget.focusNode,
                      onToggleMaximize: _toggleMaximize,
                      onActivateTextField: _activateTextField,
                      onToggleInputMode: _toggleInputMode,
                      onSubmit: _handleSubmitted,
                      onStop: widget.onStop,
                      onShowPlusMenu: _showPlusMenu,
                    )
                  : _buildTextPlaceholder(theme, borderColor),
            ),
          ),
        ],
      ),
    );
  }

  /// 文字模式占位区：无 TextField，点击后激活输入
  Widget _buildTextPlaceholder(ThemeData theme, Color borderColor) {
    return GestureDetector(
      onTap: _activateTextField,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            border: Border.all(color: borderColor, width: 1),
            borderRadius: BorderRadius.circular(24),
          ),
          height: 48,
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.mic_outlined),
                onPressed: _toggleInputMode,
                tooltip: '切换到语音输入',
                padding: const EdgeInsets.all(8),
                constraints: const BoxConstraints(),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    widget.hintText,
                    style: TextStyle(
                      fontSize: 15,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_outline),
                onPressed: _showPlusMenu,
                tooltip: '更多',
                padding: const EdgeInsets.all(8),
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
