import 'dart:convert';

import 'package:drift/drift.dart';

import '../database.dart';
import '../../domain/models/message.dart';
import '../../domain/models/media_attachment.dart';
import '../../domain/models/question_option.dart';
import '../../domain/models/thinking_step.dart';

/// 搜索结果，包含匹配的消息片段和所属聊天信息
class MessageSearchResult {
  final String chatId;
  final String chatTitle;
  final String messageContent;
  final int matchPosition;

  const MessageSearchResult({
    required this.chatId,
    required this.chatTitle,
    required this.messageContent,
    required this.matchPosition,
  });
}

class MessageDao {
  final AppDatabase _db;

  MessageDao(this._db);

  Future<ChatMessage> insert(ChatMessage message) async {
    final row = MessageRow(
      id: message.id,
      chatId: message.chatId,
      role: message.role == MessageRole.user ? 'user' : 'assistant',
      content: message.content,
      timestamp: message.timestamp,
      audioPath: message.audioPath,
      mediaJson: message.media.isNotEmpty
          ? jsonEncode(message.media.map((m) => m.toJson()).toList())
          : null,
      documentChangesJson: message.documentChanges.isNotEmpty
          ? jsonEncode(message.documentChanges.map((c) => c.toJson()).toList())
          : null,
      questionOptionsJson: message.questionOptions.isNotEmpty
          ? jsonEncode(message.questionOptions.map((o) => o.toJson()).toList())
          : null,
      thinkingStepsJson: message.thinkingSteps.isNotEmpty
          ? jsonEncode(message.thinkingSteps.map((s) => s.toJson()).toList())
          : null,
      isIncomplete: message.isIncomplete,
      completionTokens: message.completionTokens,
      promptTokens: message.promptTokens,
      cachedTokens: message.cachedTokens,
      totalPromptTokens: message.totalPromptTokens,
    );

    await _db.into(_db.messages).insert(
          MessagesCompanion.insert(
            id: row.id,
            chatId: row.chatId,
            role: row.role,
            content: row.content,
            timestamp: row.timestamp,
            audioPath: row.audioPath != null
                ? Value(row.audioPath)
                : const Value.absent(),
            mediaJson: row.mediaJson != null
                ? Value(row.mediaJson!)
                : const Value.absent(),
            documentChangesJson: row.documentChangesJson != null
                ? Value(row.documentChangesJson!)
                : const Value.absent(),
            questionOptionsJson: row.questionOptionsJson != null
                ? Value(row.questionOptionsJson!)
                : const Value.absent(),
            thinkingStepsJson: row.thinkingStepsJson != null
                ? Value(row.thinkingStepsJson!)
                : const Value.absent(),
            isIncomplete: Value(row.isIncomplete),
            completionTokens: Value(message.completionTokens),
            promptTokens: Value(message.promptTokens),
            cachedTokens: message.cachedTokens != null
                ? Value(message.cachedTokens)
                : const Value.absent(),
            totalPromptTokens: Value(message.totalPromptTokens),
          ),
        );

    return message;
  }

  Future<List<ChatMessage>> getByChatId(
    String chatId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final rows = await (_db.select(_db.messages)
          ..where((t) => t.chatId.equals(chatId))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ])
          ..limit(limit, offset: offset))
        .get();

    return rows.reversed.map(_toDomain).toList();
  }

  Future<List<ChatMessage>> getLastN(String chatId, int n) async {
    final rows = await (_db.select(_db.messages)
          ..where((t) => t.chatId.equals(chatId))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ])
          ..limit(n))
        .get();

    return rows.reversed.map(_toDomain).toList();
  }

  Future<void> deleteByChatId(String chatId) async {
    await (_db.delete(_db.messages)..where((t) => t.chatId.equals(chatId)))
        .go();
  }

  Future<void> updateContent(String messageId, String newContent) async {
    await (_db.update(_db.messages)..where((t) => t.id.equals(messageId)))
        .write(MessagesCompanion(content: Value(newContent)));
  }

  Future<void> updateTokenUsage({
    required String messageId,
    required int completionTokens,
    required int promptTokens,
    int? cachedTokens,
    int totalPromptTokens = 0,
  }) async {
    await (_db.update(_db.messages)..where((t) => t.id.equals(messageId)))
        .write(MessagesCompanion(
      completionTokens: Value(completionTokens),
      promptTokens: Value(promptTokens),
      cachedTokens:
          cachedTokens != null ? Value(cachedTokens) : const Value.absent(),
      totalPromptTokens: Value(totalPromptTokens),
    ));
  }

  Future<List<MessageSearchResult>> searchMessagesByKeyword({
    required String projectId,
    required String keyword,
    int limit = 50,
  }) async {
    final pattern = '%$keyword%';
    final query = _db.select(_db.messages).join(
      [
        innerJoin(
          _db.chats,
          _db.chats.id.equalsExp(_db.messages.chatId),
        ),
      ],
    )
      ..where(_db.chats.projectId.equals(projectId))
      ..where(_db.messages.role.equals('assistant'))
      ..where(_db.messages.content.like(pattern));

    final rows = await query.get();

    final results = <MessageSearchResult>[];
    for (final row in rows) {
      final messageRow = row.readTable(_db.messages);
      final chatRow = row.readTable(_db.chats);
      final content = messageRow.content;
      final matchIndex = content.indexOf(keyword);
      if (matchIndex >= 0) {
        results.add(MessageSearchResult(
          chatId: messageRow.chatId,
          chatTitle: chatRow.title,
          messageContent: content,
          matchPosition: matchIndex,
        ));
      }
    }
    return results;
  }

  ChatMessage _toDomain(MessageRow row) {
    final reasoning = _extractReasoning(row.content);
    final content = _extractContent(row.content);

    List<MediaAttachment> media = [];
    if (row.mediaJson != null && row.mediaJson!.isNotEmpty) {
      try {
        final list = jsonDecode(row.mediaJson!) as List<dynamic>;
        media = list
            .map((e) => MediaAttachment.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    List<DocumentChange> docChanges = [];
    if (row.documentChangesJson != null &&
        row.documentChangesJson!.isNotEmpty) {
      try {
        final list = jsonDecode(row.documentChangesJson!) as List<dynamic>;
        docChanges = list
            .map((e) => DocumentChange.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    List<QuestionOption> questionOptions = [];
    if (row.questionOptionsJson != null &&
        row.questionOptionsJson!.isNotEmpty) {
      try {
        final list = jsonDecode(row.questionOptionsJson!) as List<dynamic>;
        questionOptions = list
            .map((e) => QuestionOption.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    List<ThinkingStep> thinkingSteps = [];
    if (row.thinkingStepsJson != null && row.thinkingStepsJson!.isNotEmpty) {
      try {
        final list = jsonDecode(row.thinkingStepsJson!) as List<dynamic>;
        thinkingSteps = list
            .map((e) => thinkingStepFromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    return ChatMessage(
      id: row.id,
      chatId: row.chatId,
      role: row.role == 'user' ? MessageRole.user : MessageRole.assistant,
      content: content,
      timestamp: row.timestamp,
      audioPath: row.audioPath,
      reasoningContent: reasoning.isNotEmpty ? reasoning : null,
      media: media,
      documentChanges: docChanges,
      questionOptions: questionOptions,
      thinkingSteps: thinkingSteps,
      isIncomplete: row.isIncomplete,
      completionTokens: row.completionTokens,
      promptTokens: row.promptTokens,
      cachedTokens: row.cachedTokens,
      totalPromptTokens: row.totalPromptTokens,
    );
  }

  String _extractReasoning(String text) {
    final match =
        RegExp(r'<think>(.*?)</think>', dotAll: true).firstMatch(text);
    return match?.group(1)?.trim() ?? '';
  }

  String _extractContent(String text) {
    return text
        .replaceAll(RegExp(r'<think>.*?</think>', dotAll: true), '')
        .trim();
  }
}
