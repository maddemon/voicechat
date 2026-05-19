import 'package:flutter/material.dart';

/// 语音模式按钮组件
/// 提取自 voice_composer.dart 的 _buildVoiceButton 方法
class VoiceButton extends StatelessWidget {
  final bool isMaximized;
  final ValueChanged<bool>? onMaximizeChanged;
  final VoidCallback onToggleInputMode;
  final VoidCallback onShowPlusMenu;
  final GestureLongPressStartCallback? onLongPressStart;
  final GestureLongPressEndCallback? onLongPressEnd;

  const VoiceButton({
    super.key,
    required this.isMaximized,
    this.onMaximizeChanged,
    required this.onToggleInputMode,
    required this.onShowPlusMenu,
    this.onLongPressStart,
    this.onLongPressEnd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = theme.colorScheme.outlineVariant;

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          border: Border.all(color: borderColor, width: 1),
          borderRadius: BorderRadius.circular(24),
        ),
        height: 48,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onLongPressStart: onLongPressStart,
          onLongPressEnd: onLongPressEnd,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.keyboard_alt_outlined),
                onPressed: onToggleInputMode,
                tooltip: '切换到文字输入',
                padding: const EdgeInsets.all(8),
                constraints: const BoxConstraints(),
              ),
              Expanded(
                child: Text(
                  '按住说话',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
              const SizedBox(width: 48),
              IconButton(
                icon: const Icon(Icons.add_circle_outline),
                onPressed: onShowPlusMenu,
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
