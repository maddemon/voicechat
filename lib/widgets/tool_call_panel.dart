import 'package:flutter/material.dart';
import '../domain/models/tool_call_status.dart';

class ToolCallPanel extends StatelessWidget {
  final List<ToolCallStatus> statuses;
  final void Function(String optionLabel)? onOptionSelected;
  final bool isStreaming;

  const ToolCallPanel({
    super.key,
    required this.statuses,
    this.onOptionSelected,
    this.isStreaming = false,
  });

  List<ToolCallStatus> get _toolStatuses =>
      statuses.where((s) => s.toolName != 'ask_question').toList();

  ToolCallStatus? get _questionStatus =>
      statuses.where((s) => s.toolName == 'ask_question').firstOrNull;

  bool get _showOptions {
    final q = _questionStatus;
    if (q == null) return false;
    if (isStreaming) return false;
    if (q.options == null || q.options!.isEmpty) return false;
    return q.phase == ToolCallPhase.done;
  }

  @override
  Widget build(BuildContext context) {
    if (_toolStatuses.isEmpty) return const SizedBox.shrink();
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
        children:
            _toolStatuses.map((s) => _buildStatusRow(context, s)).toList(),
      ),
    );
  }

  Widget buildOptionButtons(BuildContext context) {
    if (!_showOptions) return const SizedBox.shrink();
    return _buildOptionButtons(context, _questionStatus!);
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

  Widget _buildOptionButtons(BuildContext context, ToolCallStatus status) {
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          children: status.options!.map((option) {
            return InkWell(
              onTap: onOptionSelected != null
                  ? () => onOptionSelected!(option.label)
                  : null,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.5),
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  option.label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
