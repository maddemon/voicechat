import 'package:flutter/material.dart';

import 'animated_text_field.dart';

class TextInputWidget extends StatelessWidget {
  final ThemeData theme;
  final Color borderColor;
  final int maxLines;
  final int defaultLines;
  final bool isMaximized;
  final bool isStreaming;
  final TextEditingController textController;
  final FocusNode focusNode;
  final VoidCallback onToggleMaximize;
  final VoidCallback onActivateTextField;
  final VoidCallback onToggleInputMode;
  final Future<void> Function(String) onSubmit;
  final VoidCallback onStop;
  final VoidCallback onShowPlusMenu;

  const TextInputWidget({
    super.key,
    required this.theme,
    required this.borderColor,
    required this.maxLines,
    required this.defaultLines,
    required this.isMaximized,
    required this.isStreaming,
    required this.textController,
    required this.focusNode,
    required this.onToggleMaximize,
    required this.onActivateTextField,
    required this.onToggleInputMode,
    required this.onSubmit,
    required this.onStop,
    required this.onShowPlusMenu,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: textController,
      builder: (context, value, child) {
        final currentLines = value.text.split('\n').length.clamp(1, maxLines);
        final hasText = value.text.isNotEmpty;
        final showSend = hasText || isStreaming;
        final showExpand = currentLines >= maxLines || isMaximized;

        if (isMaximized) {
          return _buildMaximized(context, showSend, showExpand);
        }

        return _buildNormal(context, currentLines, showSend, showExpand);
      },
    );
  }

  Widget _buildMaximized(BuildContext context, bool showSend, bool showExpand) {
    return SizedBox.expand(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            border: Border.all(color: borderColor, width: 1),
            borderRadius: BorderRadius.circular(24),
          ),
          padding: const EdgeInsets.only(left: 4, right: 4, top: 8, bottom: 4),
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: TextField(
                    controller: textController,
                    focusNode: focusNode,
                    decoration: InputDecoration(
                      hintText: '输入消息...',
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    style: theme.textTheme.bodyLarge,
                    textInputAction: TextInputAction.newline,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    keyboardType: TextInputType.multiline,
                  ),
                ),
              ),
              _buildIconRow(context, showSend, showExpand),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNormal(
    BuildContext context,
    int currentLines,
    bool showSend,
    bool showExpand,
  ) {
    final hasText = textController.text.isNotEmpty;

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          border: Border.all(color: borderColor, width: 1),
          borderRadius: BorderRadius.circular(24),
        ),
        padding: const EdgeInsets.only(left: 4.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Align(
              alignment: Alignment.bottomCenter,
              child: IconButton(
                icon: const Icon(Icons.mic_outlined, size: 20),
                onPressed: onToggleInputMode,
                tooltip: '切换到语音输入',
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(),
              ),
            ),
            Expanded(
              child: AnimatedTextField(
                textController: textController,
                focusNode: focusNode,
                isMaximized: isMaximized,
                maxLines: maxLines,
                defaultLines: defaultLines,
                onTextChanged: () {},
                toggleMaximize: onToggleMaximize,
                unfocusedHintText: '输入消息或按住说话',
                focusedHintText: '输入消息...',
              ),
            ),
            if (showSend)
              Align(
                alignment: Alignment.bottomCenter,
                child: IconButton(
                  icon: Icon(
                    isStreaming
                        ? Icons.stop_circle
                        : Icons.arrow_circle_up_outlined,
                    color: isStreaming ? Colors.red : theme.colorScheme.primary,
                  ),
                  onPressed: isStreaming
                      ? onStop
                      : () => onSubmit(textController.text),
                  tooltip: isStreaming ? '停止' : '发送',
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(),
                ),
              ),
            if (!hasText)
              Align(
                alignment: Alignment.bottomCenter,
                child: IconButton(
                  icon: const Icon(Icons.add_circle_outline, size: 20),
                  onPressed: onShowPlusMenu,
                  tooltip: '更多',
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(),
                ),
              ),
            if (!hasText && showExpand)
              Align(
                alignment: Alignment.bottomCenter,
                child: IconButton(
                  icon: Icon(
                    isMaximized ? Icons.close_fullscreen : Icons.open_in_full,
                    size: 18,
                    color: theme.colorScheme.outline,
                  ),
                  onPressed: onToggleMaximize,
                  tooltip: isMaximized ? '收起' : '展开',
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildIconRow(
      BuildContext context, bool showSend, bool showExpand) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (showSend)
          IconButton(
            icon: Icon(
              isStreaming
                  ? Icons.stop_circle
                  : Icons.arrow_circle_up_outlined,
              color: isStreaming ? Colors.red : theme.colorScheme.primary,
            ),
            onPressed: isStreaming
                ? onStop
                : () => onSubmit(textController.text),
            tooltip: isStreaming ? '停止' : '发送',
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
          ),
        if (!showSend)
          IconButton(
            icon: const Icon(Icons.add_circle_outline, size: 20),
            onPressed: onShowPlusMenu,
            tooltip: '更多',
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
          ),
        if (showExpand)
          IconButton(
            icon: Icon(
              isMaximized ? Icons.close_fullscreen : Icons.open_in_full,
              size: 18,
              color: theme.colorScheme.outline,
            ),
            onPressed: onToggleMaximize,
            tooltip: isMaximized ? '收起' : '展开',
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
          ),
      ],
    );
  }
}
