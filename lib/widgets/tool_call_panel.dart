import 'package:flutter/material.dart';
import '../domain/models/tool_call_status.dart';

class ToolCallPanel extends StatelessWidget {
  final List<ToolCallStatus> statuses;

  const ToolCallPanel({super.key, required this.statuses});

  @override
  Widget build(BuildContext context) {
    if (statuses.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: statuses.map((s) => _buildStatusRow(context, s)).toList(),
      ),
    );
  }

  Widget _buildStatusRow(BuildContext context, ToolCallStatus status) {
    final theme = Theme.of(context);
    final icon = ToolCallStatus.displayIcons[status.toolName] ?? '🔧';
    final color = switch (status.phase) {
      ToolCallPhase.running => theme.colorScheme.primary,
      ToolCallPhase.done => theme.colorScheme.tertiary,
      ToolCallPhase.error => theme.colorScheme.error,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          if (status.phase == ToolCallPhase.running)
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: color,
              ),
            )
          else
            Icon(
              status.phase == ToolCallPhase.done
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
              size: 14,
              color: color,
            ),
          const SizedBox(width: 6),
          Text(icon, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              status.phase == ToolCallPhase.running
                  ? '正在${status.displayName}...'
                  : status.summary ?? status.displayName,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
