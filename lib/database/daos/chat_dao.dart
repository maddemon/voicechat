import 'package:drift/drift.dart';

import '../database.dart';
import '../../domain/models/chat.dart';

class ChatDao {
  final AppDatabase _db;

  ChatDao(this._db);

  Future<Chat> create({String? projectId, required String title}) async {
    final now = DateTime.now();
    final chat = Chat(
      projectId: projectId,
      title: title,
      createdAt: now,
      updatedAt: now,
    );

    await _db.into(_db.chats).insert(
          ChatsCompanion.insert(
            id: chat.id,
            projectId:
                projectId != null ? Value(projectId) : const Value.absent(),
            title: chat.title,
            createdAt: chat.createdAt,
            updatedAt: chat.updatedAt,
          ),
        );

    return chat;
  }

  Future<List<Chat>> getByProjectId(String projectId) async {
    final rows = await (_db.select(_db.chats)
          ..where((t) => t.projectId.equals(projectId))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc)
          ]))
        .get();

    return rows.map(_toDomain).toList();
  }

  Future<Chat?> getById(String id) async {
    final rows =
        await (_db.select(_db.chats)..where((t) => t.id.equals(id))).get();
    if (rows.isEmpty) return null;
    return _toDomain(rows.first);
  }

  Future<List<Chat>> getAll() async {
    final rows = await (_db.select(_db.chats)
          ..where((t) => t.projectId.isNull())
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc)
          ]))
        .get();

    return rows.map(_toDomain).toList();
  }

  Future<List<Chat>> getRecent(int limit) async {
    final rows = await (_db.select(_db.chats)
          ..where((t) => t.projectId.isNull())
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();

    return rows.map(_toDomain).toList();
  }

  Future<List<Chat>> searchByProjectId(String projectId, String query) async {
    final pattern = '%$query%';
    final rows = await (_db.select(_db.chats)
          ..where((t) =>
              t.projectId.equals(projectId) &
              (t.title.like(pattern) | t.summary.like(pattern)))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc)
          ]))
        .get();

    return rows.map(_toDomain).toList();
  }

  Future<List<({String title, String summary})>> getSummariesByProject(
    String projectId, {
    int limit = 5,
  }) async {
    final rows = await (_db.select(_db.chats)
          ..where((t) => t.projectId.equals(projectId) & t.summary.isNotNull())
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();

    return rows
        .map((r) => (title: r.title, summary: r.summary ?? ''))
        .where((r) => r.summary.isNotEmpty)
        .toList();
  }

  Future<void> touchUpdatedAt(String id) async {
    await (_db.update(_db.chats)..where((t) => t.id.equals(id))).write(
      ChatsCompanion(
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> updateTitle(String id, String title) async {
    await (_db.update(_db.chats)..where((t) => t.id.equals(id))).write(
      ChatsCompanion(
        title: Value(title),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> updateSummary(String id, String summary) async {
    await (_db.update(_db.chats)..where((t) => t.id.equals(id))).write(
      ChatsCompanion(
        summary: Value(summary),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> delete(String id) async {
    await (_db.delete(_db.chats)..where((t) => t.id.equals(id))).go();
  }

  Chat _toDomain(ChatRow row) {
    return Chat(
      id: row.id,
      projectId: row.projectId,
      title: row.title,
      summary: row.summary ?? '',
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }
}
