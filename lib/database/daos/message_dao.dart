import 'package:drift/drift.dart';

import '../database.dart';
import '../../domain/models/message.dart';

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

  ChatMessage _toDomain(MessageRow row) {
    final reasoning = _extractReasoning(row.content);
    final content = _extractContent(row.content);
    return ChatMessage(
      id: row.id,
      chatId: row.chatId,
      role: row.role == 'user' ? MessageRole.user : MessageRole.assistant,
      content: content,
      timestamp: row.timestamp,
      audioPath: row.audioPath,
      reasoningContent: reasoning.isNotEmpty ? reasoning : null,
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
