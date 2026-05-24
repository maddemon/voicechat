import 'package:flutter/material.dart';

class AnimatedTextField extends StatefulWidget {
  final TextEditingController textController;
  final FocusNode focusNode;
  final bool isMaximized;
  final int maxLines;
  final int defaultLines;
  final VoidCallback onTextChanged;
  final VoidCallback toggleMaximize;
  final String unfocusedHintText;
  final String focusedHintText;

  const AnimatedTextField({
    super.key,
    required this.textController,
    required this.focusNode,
    required this.isMaximized,
    required this.maxLines,
    required this.defaultLines,
    required this.onTextChanged,
    required this.toggleMaximize,
    required this.unfocusedHintText,
    required this.focusedHintText,
  });

  @override
  State<AnimatedTextField> createState() => _AnimatedTextFieldState();
}

class _AnimatedTextFieldState extends State<AnimatedTextField> {
  int _currentMaxLines = 1;
  bool _hasFocus = false;

  @override
  void initState() {
    super.initState();
    widget.textController.addListener(_onTextChanged);
    widget.focusNode.addListener(_onFocusChanged);
    _hasFocus = widget.focusNode.hasFocus;
  }

  @override
  void dispose() {
    widget.textController.removeListener(_onTextChanged);
    widget.focusNode.removeListener(_onFocusChanged);
    super.dispose();
  }

  void _onTextChanged() {
    final lines = widget.textController.text.split('\n').length;
    final newMaxLines = lines.clamp(widget.defaultLines, widget.maxLines);
    if (newMaxLines != _currentMaxLines) {
      setState(() {
        _currentMaxLines = newMaxLines;
      });
    }
    widget.onTextChanged();
  }

  void _onFocusChanged() {
    final focused = widget.focusNode.hasFocus;
    if (focused != _hasFocus) {
      setState(() {
        _hasFocus = focused;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxLines = widget.isMaximized ? null : (widget.maxLines);
    final hintText =
        _hasFocus ? widget.focusedHintText : widget.unfocusedHintText;

    return Stack(
      children: [
        TextField(
          controller: widget.textController,
          focusNode: widget.focusNode,
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: TextStyle(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
            ),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 0,
              vertical: 12,
            ),
          ),
          style: theme.textTheme.bodyLarge,
          textInputAction: TextInputAction.newline,
          minLines: 1,
          maxLines: maxLines,
          keyboardType: TextInputType.multiline,
        ),
      ],
    );
  }
}
