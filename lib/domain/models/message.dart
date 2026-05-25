import 'package:openai_dart/openai_dart.dart' as oai;
import 'package:uuid/uuid.dart';

import 'question_option.dart';
import 'thinking_step.dart';
import 'media_attachment.dart';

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
  final bool isIncomplete;
  final int completionTokens;
  final int promptTokens;
  final int? cachedTokens;
  final int totalPromptTokens;
  final List<MediaAttachment> media;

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
    this.isIncomplete = false,
    this.completionTokens = 0,
    this.promptTokens = 0,
    this.cachedTokens,
    this.totalPromptTokens = 0,
    this.media = const [],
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
    bool? isIncomplete,
    int? completionTokens,
    int? promptTokens,
    int? cachedTokens,
    int? totalPromptTokens,
    List<MediaAttachment>? media,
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
      isIncomplete: isIncomplete ?? this.isIncomplete,
      completionTokens: completionTokens ?? this.completionTokens,
      promptTokens: promptTokens ?? this.promptTokens,
      cachedTokens: cachedTokens ?? this.cachedTokens,
      totalPromptTokens: totalPromptTokens ?? this.totalPromptTokens,
      media: media ?? this.media,
    );
  }
}

class _SystemEntry {
  final String content;
  const _SystemEntry(this.content);
}

List<_SystemEntry> _buildContextEntries({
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
  final entries = <_SystemEntry>[];
  if (systemPrompt.isNotEmpty) {
    entries.add(_SystemEntry(systemPrompt));
  }
  if (documents != null && documents.isNotEmpty) {
    final docNames = documents.join(', ');
    entries.add(
      _SystemEntry(
        '你有以下参考文档可供查阅：$docNames。'
        '需要详细内容时，请使用 read_document 工具读取文档全文。',
      ),
    );
  }
  if (projectSummary != null && projectSummary.isNotEmpty) {
    entries.add(_SystemEntry('【项目进展】$projectSummary'));
  }
  if (chatSummary != null && chatSummary.isNotEmpty) {
    entries.add(_SystemEntry('【本次对话背景】$chatSummary'));
  }
  if (focusDocument != null && focusDocument.isNotEmpty) {
    entries.add(
      _SystemEntry('当前焦点文档：$focusDocument。用户说"修改文档"时默认指此文档。'),
    );
  }
  if (documentIndex != null && documentIndex.isNotEmpty) {
    entries.add(_SystemEntry('【项目文档】\n$documentIndex'));
  }
  if (memoryContext != null && memoryContext.isNotEmpty) {
    entries.add(_SystemEntry('【相关记忆】\n$memoryContext'));
  }
  if (otherChatSummaries != null && otherChatSummaries.isNotEmpty) {
    entries.add(_SystemEntry('【其他对话】\n$otherChatSummaries'));
  }
  if (searchEnabled) {
    entries.add(
      _SystemEntry(
        '你拥有联网搜索能力。当用户询问实时信息、最新资讯、'
        '或你对某些内容不确定时，请使用 web_search 工具搜索互联网获取最新信息。',
      ),
    );
  }
  return entries;
}

List<ChatMessage> _truncateHistoryByTokens(
  List<ChatMessage> history,
  int maxTokens, {
  int tokensPerMessage = 50,
}) {
  if (history.isEmpty) return history;
  var used = 0;
  final kept = <ChatMessage>[];
  for (var i = history.length - 1; i >= 0; i--) {
    final est = _estimateMessageTokens(history[i], tokensPerMessage);
    if (used + est > maxTokens && kept.isNotEmpty) break;
    kept.insert(0, history[i]);
    used += est;
  }
  return kept;
}

int _estimateMessageTokens(ChatMessage msg, int fallback) {
  if (msg.content.isEmpty) return fallback;
  final est = (msg.content.length * 0.6).ceil();
  return est < (fallback ~/ 2) ? fallback ~/ 2 : est;
}

List<ChatMessage> _truncateHistory(
  List<ChatMessage> history,
  int maxHistoryLength,
) {
  return history.length > maxHistoryLength
      ? history.sublist(history.length - maxHistoryLength)
      : history;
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
  int? maxHistoryTokens,
  List<MediaAttachment> currentUserMedia = const [],
}) {
  final entries = _buildContextEntries(
    systemPrompt: systemPrompt,
    history: history,
    currentUserMessage: currentUserMessage,
    maxHistoryLength: maxHistoryLength,
    chatSummary: chatSummary,
    projectSummary: projectSummary,
    documents: documents,
    searchEnabled: searchEnabled,
    focusDocument: focusDocument,
    documentIndex: documentIndex,
    memoryContext: memoryContext,
    otherChatSummaries: otherChatSummaries,
  );
  final messages = <oai.ChatMessage>[];
  for (final entry in entries) {
    messages.add(oai.ChatMessage.system(entry.content));
  }
  final truncatedHistory = maxHistoryTokens != null && maxHistoryTokens > 0
      ? _truncateHistoryByTokens(history, maxHistoryTokens)
      : _truncateHistory(history, maxHistoryLength);
  for (final msg in truncatedHistory) {
    if (msg.role == MessageRole.user) {
      if (msg.media.isNotEmpty) {
        final parts = <oai.ContentPart>[
          oai.ContentPart.text(msg.content),
          for (final m in msg.media)
            if (m.type == 'image')
              oai.ContentPart.imageBase64(data: m.data, mediaType: m.mediaType!)
            else if (m.type == 'file')
              oai.ContentPart.fileData(
                data: m.data,
                mediaType: m.mediaType!,
                filename: m.filename,
              ),
        ];
        messages.add(oai.ChatMessage.user(parts));
      } else {
        messages.add(oai.ChatMessage.user(msg.content));
      }
    } else {
      messages.add(oai.ChatMessage.assistant(content: msg.content));
    }
  }
  final lastUserMsg = truncatedHistory.reversed
      .cast<ChatMessage?>()
      .firstWhere((m) => m!.role == MessageRole.user, orElse: () => null);
  if (lastUserMsg?.content != currentUserMessage) {
    if (currentUserMedia.isNotEmpty) {
      final parts = <oai.ContentPart>[
        oai.ContentPart.text(currentUserMessage),
        for (final m in currentUserMedia)
          if (m.type == 'image')
            oai.ContentPart.imageBase64(data: m.data, mediaType: m.mediaType!)
          else if (m.type == 'file')
            oai.ContentPart.fileData(
              data: m.data,
              mediaType: m.mediaType!,
              filename: m.filename,
            ),
      ];
      messages.add(oai.ChatMessage.user(parts));
    } else {
      messages.add(oai.ChatMessage.user(currentUserMessage));
    }
  }
  return messages;
}
