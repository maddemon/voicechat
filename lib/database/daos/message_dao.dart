import 'package:drift/drift.dart';

import '../database.dart';
import '../../domain/models/message.dart';

class MessageDao {
  final AppDatabase _db;

  MessageDao(this._db);

  Future<ChatMessage> insert(ChatMessage message) async {
    final row = MessageRow(
      id: message.id,
      projectId: message.projectId,
      role: message.role == MessageRole.user ? 'user' : 'assistant',
      content: message.content,
      timestamp: message.timestamp,
      audioPath: message.audioPath,
    );

    await _db.into(_db.messages).insert(
          MessagesCompanion.insert(
            id: row.id,
            projectId: row.projectId,
            role: row.role,
            content: row.content,
            timestamp: row.timestamp,
            audioPath: row.audioPath != null ? Value(row.audioPath) : const Value.absent(),
          ),
        );

    return message;
  }

  Future<List<ChatMessage>> getByProjectId(
    String projectId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final rows = await (_db.select(_db.messages)
          ..where((t) => t.projectId.equals(projectId))
          ..orderBy([(t) => OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)])
          ..limit(limit, offset: offset))
        .get();

    return rows.reversed.map(_toDomain).toList();
  }

  Future<List<ChatMessage>> getLastN(String projectId, int n) async {
    final rows = await (_db.select(_db.messages)
          ..where((t) => t.projectId.equals(projectId))
          ..orderBy([(t) => OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)])
          ..limit(n))
        .get();

    return rows.reversed.map(_toDomain).toList();
  }

  Future<void> deleteByProjectId(String projectId) async {
    await (_db.delete(_db.messages)..where((t) => t.projectId.equals(projectId))).go();
  }

  ChatMessage _toDomain(MessageRow row) {
    return ChatMessage(
      id: row.id,
      projectId: row.projectId,
      role: row.role == 'user' ? MessageRole.user : MessageRole.assistant,
      content: row.content,
      timestamp: row.timestamp,
      audioPath: row.audioPath,
    );
  }
}