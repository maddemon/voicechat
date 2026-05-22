import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../domain/models/thinking_step.dart';
import '../domain/models/tool_call_status.dart';

class ThinkingPanel extends StatelessWidget {
  final List<ThinkingStep> steps;
  final bool isStreaming;
  final String messageId;
  final bool expanded;
  final ValueChanged<bool> onExpandedChanged;
  final void Function(String optionLabel)? onOptionSelected;

  const ThinkingPanel({
    super.key,
    required this.steps,
    required this.isStreaming,
    required this.messageId,
    required this.expanded,
    required this.onExpandedChanged,
    this.onOptionSelected,
  });

  bool get _hasContent => steps.isNotEmpty;

  List<ThinkingStep> get _visibleSteps => steps.where((s) {
        if (s is ToolCallStep) return s.status.toolName != 'ask_question';
        return true;
      }).toList();

  ToolCallStatus? get _questionStatus => steps
      .whereType<ToolCallStep>()
      .where((s) => s.status.toolName == 'ask_question')
      .firstOrNull
      ?.status;

  bool get _showOptions {
    if (isStreaming) return false;
    final q = _questionStatus;
    if (q == null) return false;
    return q.phase == ToolCallPhase.done &&
        q.options != null &&
        q.options!.isNotEmpty;
  }

  int get _completedSteps => steps
      .whereType<ToolCallStep>()
      .where((s) => s.status.phase == ToolCallPhase.done)
      .length;

  bool get _isWorking => isStreaming && _hasContent;

  String get _headerLabel {
    if (_isWorking) {
      ToolCallStep? runningStep;
      for (final s in steps.whereType<ToolCallStep>()) {
        if (s.status.phase == ToolCallPhase.running) {
          runningStep = s;
          break;
        }
      }
      if (runningStep != null) {
        return '正在${runningStep.status.displayName}...';
      }
      return '正在思考...';
    }
    if (_completedSteps > 0) {
      return '已思考（$_completedSteps 个步骤）';
    }
    return '思考过程';
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasContent) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final visibleSteps = _visibleSteps;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () => onExpandedChanged(!expanded),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainer.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_isWorking)
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: theme.colorScheme.primary.withValues(alpha: 0.7),
                    ),
                  )
                else
                  Icon(
                    Icons.psychology_outlined,
                    size: 14,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                const SizedBox(width: 6),
                Text(
                  _headerLabel,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  expanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: 14,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ],
            ),
          ),
        ),
        AnimatedCrossFade(
          firstChild: const SizedBox.shrink(),
          secondChild: Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainer.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(8),
              border: Border(
                left: BorderSide(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.15),
                  width: 2,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: visibleSteps
                  .map((step) => _buildStep(context, step, theme))
                  .toList(),
            ),
          ),
          crossFadeState:
              expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          duration: const Duration(milliseconds: 200),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildStep(BuildContext context, ThinkingStep step, ThemeData theme) {
    if (step is ReasoningStep) {
      return _buildReasoningBlock(step, theme);
    }
    if (step is ToolCallStep) {
      return _buildToolStepRow(step.status, theme);
    }
    return const SizedBox.shrink();
  }

  Widget _buildReasoningBlock(ReasoningStep step, ThemeData theme) {
    if (step.text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: MarkdownBody(
        data: step.text,
        styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
          p: TextStyle(
            fontSize: 13,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
            height: 1.4,
          ),
          code: TextStyle(
            fontSize: 12,
            fontFamily: 'monospace',
            color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
            backgroundColor:
                theme.colorScheme.surfaceContainer.withValues(alpha: 0.5),
          ),
          h1: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
          h2: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
          h3: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
          blockquote: TextStyle(
            fontSize: 13,
            fontStyle: FontStyle.italic,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
          ),
          listBullet: TextStyle(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
          ),
        ),
      ),
    );
  }

  Widget _buildToolStepRow(ToolCallStatus status, ThemeData theme) {
    final icon = ToolCallStatus.displayIcons[status.toolName] ?? '🔧';
    final isRunning = status.phase == ToolCallPhase.running;
    final isDone = status.phase == ToolCallPhase.done;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isRunning)
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: theme.colorScheme.primary.withValues(alpha: 0.7),
              ),
            )
          else
            Icon(
              isDone ? Icons.check_circle_outline : Icons.error_outline,
              size: 14,
              color:
                  isDone ? theme.colorScheme.tertiary : theme.colorScheme.error,
            ),
          const SizedBox(width: 6),
          Text(icon, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              isRunning
                  ? '正在${status.displayName}...'
                  : status.summary ?? status.displayName,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDone
                    ? theme.colorScheme.tertiary
                    : theme.colorScheme.onSurface.withValues(alpha: 0.45),
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget buildOptionButtons(BuildContext context) {
    if (!_showOptions) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final status = _questionStatus!;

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
