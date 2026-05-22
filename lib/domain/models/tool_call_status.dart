import 'question_option.dart';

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
  final String? questionText;
  final List<QuestionOption>? options;

  const ToolCallStatus({
    required this.toolCallId,
    required this.toolName,
    required this.displayName,
    required this.phase,
    this.summary,
    this.detail,
    required this.startTime,
    this.elapsed,
    this.questionText,
    this.options,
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
    String? questionText,
    List<QuestionOption>? options,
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
      questionText: questionText ?? this.questionText,
      options: options ?? this.options,
    );
  }

  static const Map<String, String> displayNames = {
    'web_search': '搜索',
    'read_document': '读取',
    'create_document': '创建',
    'update_document': '修改',
    'list_documents': '列出文档',
    'summarize_to_document': '整理',
    'search_memory': '搜索记忆',
    'add_to_favorites': '收藏',
    'ask_question': '提问',
  };

  static const Map<String, String> displayIcons = {
    'web_search': '🔍',
    'read_document': '📄',
    'create_document': '✍️',
    'update_document': '✍️',
    'list_documents': '📋',
    'summarize_to_document': '📝',
    'search_memory': '🧠',
    'add_to_favorites': '⭐',
    'ask_question': '❓',
  };
}
