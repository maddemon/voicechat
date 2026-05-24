import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../domain/models/thinking_step.dart';
import '../domain/models/tool_call_status.dart';
import '../utils/markdown_style_builder.dart';

class ThinkingPanel extends StatefulWidget {
  final List<ThinkingStep> steps;
  final bool isStreaming;
  final String messageId;
  final void Function(String optionLabel)? onOptionSelected;

  const ThinkingPanel({
    super.key,
    required this.steps,
    required this.isStreaming,
    required this.messageId,
    this.onOptionSelected,
  });

  @override
  State<ThinkingPanel> createState() => _ThinkingPanelState();
}

class _ThinkingPanelState extends State<ThinkingPanel> {
  bool _expanded = false;

  bool get _hasContent => widget.steps.isNotEmpty;

  List<ThinkingStep> get _visibleSteps => widget.steps.where((s) {
        if (s is ToolCallStep) return s.status.toolName != 'ask_question';
        return true;
      }).toList();

  ToolCallStatus? get _questionStatus => widget.steps
      .whereType<ToolCallStep>()
      .where((s) => s.status.toolName == 'ask_question')
      .firstOrNull
      ?.status;

  bool get _showOptions {
    if (widget.isStreaming) return false;
    final q = _questionStatus;
    if (q == null) return false;
    return q.phase == ToolCallPhase.done &&
        q.options != null &&
        q.options!.isNotEmpty;
  }

  int get _completedSteps => widget.steps
      .where((s) =>
          (s is ToolCallStep && s.status.phase == ToolCallPhase.done) ||
          (s is ReasoningStep && !s.isStreaming))
      .length;

  bool get _isWorking => widget.isStreaming && _hasContent;

  String get _headerLabel {
    if (_isWorking) {
      ToolCallStep? runningStep;
      for (final s in widget.steps.whereType<ToolCallStep>()) {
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
      return '已思考';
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
          onTap: () => setState(() => _expanded = !_expanded),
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
                  _expanded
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
              _expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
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
    final styleSheet = MarkdownStyleBuilder.build(
      theme,
      variant: MarkdownStyleVariant.reasoning,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: MarkdownBody(
        data: step.text,
        styleSheet: styleSheet,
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
}

class ThinkingPanelOptions extends StatelessWidget {
  final List<ThinkingStep> steps;
  final bool isStreaming;
  final void Function(String optionLabel)? onOptionSelected;

  const ThinkingPanelOptions({
    super.key,
    required this.steps,
    required this.isStreaming,
    this.onOptionSelected,
  });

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

  @override
  Widget build(BuildContext context) {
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
