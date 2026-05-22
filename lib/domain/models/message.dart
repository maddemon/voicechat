import 'package:openai_dart/openai_dart.dart' as oai;
import 'package:uuid/uuid.dart';

import 'question_option.dart';
import 'thinking_step.dart';

enum MessageRole { user, assistant }

class DocumentChange {
  final String documentId;
  final String displayName;
  final int added;
  final int removed;
  final String diffSummary;

  const DocumentChange({
    required this.documentId,
    required this.displayName,
    required this.added,
    required this.removed,
    required this.diffSummary,
  });

  @override
  String toString() => '📄 $displayName [+$added -$removed]';

  Map<String, dynamic> toJson() => {
        'documentId': documentId,
        'displayName': displayName,
        'added': added,
        'removed': removed,
        'diffSummary': diffSummary,
      };

  factory DocumentChange.fromJson(Map<String, dynamic> json) => DocumentChange(
        documentId:
            json['documentId'] as String? ?? json['filename'] as String? ?? '',
        displayName:
            json['displayName'] as String? ?? json['filename'] as String? ?? '',
        added: json['added'] as int,
        removed: json['removed'] as int,
        diffSummary: json['diffSummary'] as String,
      );
}

class ChatMessage {
  final String id;
  final String chatId;
  final MessageRole role;
  final String content;
  final DateTime timestamp;
  final String? audioPath;
  final String? reasoningContent;
  final List<DocumentChange> documentChanges;
  final List<QuestionOption> questionOptions;
  final List<ThinkingStep> thinkingSteps;

  ChatMessage({
    String? id,
    required this.chatId,
    required this.role,
    required this.content,
    DateTime? timestamp,
    this.audioPath,
    this.reasoningContent,
    this.documentChanges = const [],
    this.questionOptions = const [],
    this.thinkingSteps = const [],
  })  : id = id ?? const Uuid().v4(),
        timestamp = timestamp ?? DateTime.now();

  Map<String, String> toLLMMessage() {
    return {
      'role': role == MessageRole.user ? 'user' : 'assistant',
      'content': content,
    };
  }

  ChatMessage copyWith({
    String? id,
    String? chatId,
    MessageRole? role,
    String? content,
    DateTime? timestamp,
    String? audioPath,
    String? reasoningContent,
    List<DocumentChange>? documentChanges,
    List<QuestionOption>? questionOptions,
    List<ThinkingStep>? thinkingSteps,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      chatId: chatId ?? this.chatId,
      role: role ?? this.role,
      content: content ?? this.content,
      timestamp: timestamp ?? this.timestamp,
      audioPath: audioPath ?? this.audioPath,
      reasoningContent: reasoningContent ?? this.reasoningContent,
      documentChanges: documentChanges ?? this.documentChanges,
      questionOptions: questionOptions ?? this.questionOptions,
      thinkingSteps: thinkingSteps ?? this.thinkingSteps,
    );
  }
}

List<Map<String, String>> buildContextMessages({
  required String systemPrompt,
  required List<ChatMessage> history,
  required String currentUserMessage,
  int maxHistoryLength = 20,
  String? chatSummary,
  String? projectSummary,
  List<String>? documents,
  bool searchEnabled = false,
  String? focusDocument,
  String? documentIndex,
  String? memoryContext,
  String? otherChatSummaries,
}) {
  final messages = <Map<String, String>>[];
  if (systemPrompt.isNotEmpty) {
    messages.add({'role': 'system', 'content': systemPrompt});
  }
  if (projectSummary != null && projectSummary.isNotEmpty) {
    messages.add({'role': 'system', 'content': '【项目进展】$projectSummary'});
  }
  if (chatSummary != null && chatSummary.isNotEmpty) {
    messages.add({'role': 'system', 'content': '【本次对话背景】$chatSummary'});
  }
  if (documentIndex != null && documentIndex.isNotEmpty) {
    messages.add({'role': 'system', 'content': '【项目文档】\n$documentIndex'});
  }
  if (memoryContext != null && memoryContext.isNotEmpty) {
    messages.add({'role': 'system', 'content': '【相关记忆】\n$memoryContext'});
  }
  if (otherChatSummaries != null && otherChatSummaries.isNotEmpty) {
    messages.add({'role': 'system', 'content': '【其他对话】\n$otherChatSummaries'});
  }
  if (focusDocument != null && focusDocument.isNotEmpty) {
    messages.add({
      'role': 'system',
      'content': '当前焦点文档：$focusDocument。用户说"修改文档"时默认指此文档。',
    });
  }
  if (documents != null && documents.isNotEmpty) {
    final docNames = documents.join(', ');
    messages.add({
      'role': 'system',
      'content': '你有以下参考文档可供查阅：$docNames。'
          '需要详细内容时，请使用 read_document 工具读取文档全文。',
    });
  }
  if (searchEnabled) {
    messages.add({
      'role': 'system',
      'content': '你拥有联网搜索能力。当用户询问实时信息、最新资讯、'
          '或你对某些内容不确定时，请使用 web_search 工具搜索互联网获取最新信息。',
    });
  }
  final recentHistory = history.length > maxHistoryLength
      ? history.sublist(history.length - maxHistoryLength)
      : history;
  for (final msg in recentHistory) {
    messages.add(msg.toLLMMessage());
  }
  messages.add({'role': 'user', 'content': currentUserMessage});
  return messages;
}

List<oai.ChatMessage> buildApiContextMessages({
  required String systemPrompt,
  required List<ChatMessage> history,
  required String currentUserMessage,
  int maxHistoryLength = 20,
  String? chatSummary,
  String? projectSummary,
  List<String>? documents,
  bool searchEnabled = false,
  String? focusDocument,
  String? documentIndex,
  String? memoryContext,
  String? otherChatSummaries,
}) {
  final messages = <oai.ChatMessage>[];
  if (systemPrompt.isNotEmpty) {
    messages.add(oai.ChatMessage.system(systemPrompt));
  }
  if (projectSummary != null && projectSummary.isNotEmpty) {
    messages.add(oai.ChatMessage.system('【项目进展】$projectSummary'));
  }
  if (chatSummary != null && chatSummary.isNotEmpty) {
    messages.add(oai.ChatMessage.system('【本次对话背景】$chatSummary'));
  }
  if (documentIndex != null && documentIndex.isNotEmpty) {
    messages.add(oai.ChatMessage.system('【项目文档】\n$documentIndex'));
  }
  if (memoryContext != null && memoryContext.isNotEmpty) {
    messages.add(oai.ChatMessage.system('【相关记忆】\n$memoryContext'));
  }
  if (otherChatSummaries != null && otherChatSummaries.isNotEmpty) {
    messages.add(oai.ChatMessage.system('【其他对话】\n$otherChatSummaries'));
  }
  if (focusDocument != null && focusDocument.isNotEmpty) {
    messages.add(oai.ChatMessage.system(
      '当前焦点文档：$focusDocument。用户说"修改文档"时默认指此文档。',
    ));
  }
  if (documents != null && documents.isNotEmpty) {
    final docNames = documents.join(', ');
    messages.add(oai.ChatMessage.system(
      '你有以下参考文档可供查阅：$docNames。'
      '需要详细内容时，请使用 read_document 工具读取文档全文。',
    ));
  }
  if (searchEnabled) {
    messages.add(oai.ChatMessage.system(
      '你拥有联网搜索能力。当用户询问实时信息、最新资讯、'
      '或你对某些内容不确定时，请使用 web_search 工具搜索互联网获取最新信息。',
    ));
  }
  final recentHistory = history.length > maxHistoryLength
      ? history.sublist(history.length - maxHistoryLength)
      : history;
  for (final msg in recentHistory) {
    if (msg.role == MessageRole.user) {
      messages.add(oai.ChatMessage.user(msg.content));
    } else {
      messages.add(oai.ChatMessage.assistant(content: msg.content));
    }
  }
  messages.add(oai.ChatMessage.user(currentUserMessage));
  return messages;
}
