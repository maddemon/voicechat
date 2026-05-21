enum ToolCallPhase { running, done, error }

class ToolCallStatus {
  final String toolCallId;
  final String toolName;
  final String displayName;
  final ToolCallPhase phase;
  final String? summary;
  final String? detail;
  final DateTime startTime;
  final Duration? elapsed;

  const ToolCallStatus({
    required this.toolCallId,
    required this.toolName,
    required this.displayName,
    required this.phase,
    this.summary,
    this.detail,
    required this.startTime,
    this.elapsed,
  });

  ToolCallStatus copyWith({
    String? toolCallId,
    String? toolName,
    String? displayName,
    ToolCallPhase? phase,
    String? summary,
    String? detail,
    DateTime? startTime,
    Duration? elapsed,
  }) {
    return ToolCallStatus(
      toolCallId: toolCallId ?? this.toolCallId,
      toolName: toolName ?? this.toolName,
      displayName: displayName ?? this.displayName,
      phase: phase ?? this.phase,
      summary: summary ?? this.summary,
      detail: detail ?? this.detail,
      startTime: startTime ?? this.startTime,
      elapsed: elapsed ?? this.elapsed,
    );
  }

  static const Map<String, String> displayNames = {
    'web_search': '搜索',
    'read_document': '读取',
    'create_document': '创建',
    'update_document': '修改',
    'list_documents': '列出文档',
    'summarize_to_document': '整理',
  };

  static const Map<String, String> displayIcons = {
    'web_search': '🔍',
    'read_document': '📄',
    'create_document': '✍️',
    'update_document': '✍️',
    'list_documents': '📋',
    'summarize_to_document': '📝',
  };
}
