import 'tool_call_status.dart';

sealed class ThinkingStep {
  const ThinkingStep();

  Map<String, dynamic> toJson();
}

class ReasoningStep extends ThinkingStep {
  final String text;
  final bool isStreaming;

  const ReasoningStep({required this.text, this.isStreaming = false});

  @override
  Map<String, dynamic> toJson() => {
        'type': 'reasoning',
        'text': text,
      };
}

class ToolCallStep extends ThinkingStep {
  final ToolCallStatus status;

  const ToolCallStep({required this.status});

  @override
  Map<String, dynamic> toJson() => {
        'type': 'tool_call',
        'toolCallId': status.toolCallId,
        'toolName': status.toolName,
        'displayName': status.displayName,
        'phase': status.phase.name,
        'summary': status.summary,
        'elapsed': status.elapsed?.inMilliseconds,
      };
}

ThinkingStep thinkingStepFromJson(Map<String, dynamic> json) {
  final type = json['type'] as String;
  if (type == 'reasoning') {
    return ReasoningStep(text: json['text'] as String? ?? '');
  }
  return ToolCallStep(
    status: ToolCallStatus(
      toolCallId: json['toolCallId'] as String? ?? '',
      toolName: json['toolName'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      phase: json['phase'] == 'running'
          ? ToolCallPhase.running
          : json['phase'] == 'error'
              ? ToolCallPhase.error
              : ToolCallPhase.done,
      summary: json['summary'] as String?,
      startTime: DateTime.now(),
      elapsed: json['elapsed'] != null
          ? Duration(milliseconds: json['elapsed'] as int)
          : null,
    ),
  );
}
