import 'package:flutter/material.dart';

/// 可复用的配置状态徽章组件
class StatusBadge extends StatelessWidget {
  final bool isReady;
  final String readyText;
  final String pendingText;
  final Color? readyColor;

  const StatusBadge({
    super.key,
    required this.isReady,
    required this.readyText,
    required this.pendingText,
    this.readyColor,
  });

  @override
  Widget build(BuildContext context) {
    final color = isReady ? (readyColor ?? Colors.green) : Colors.grey;
    final text = isReady ? readyText : pendingText;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(fontSize: 12, color: color),
          ),
        ],
      ),
    );
  }
}
