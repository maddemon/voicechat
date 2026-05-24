import 'package:drift/drift.dart';

import '../database.dart';

class MemoryDao {
  final AppDatabase _db;

  MemoryDao(this._db);

  Future<void> create(MemoriesCompanion memory) async {
    await _db.into(_db.memories).insert(memory);
  }

  Future<void> createBatch(List<MemoriesCompanion> memories) async {
    await _db.batch((b) {
      b.insertAll(_db.memories, memories);
    });
  }

  Future<MemoryRow?> getById(String id) async {
    final rows =
        await (_db.select(_db.memories)..where((t) => t.id.equals(id))).get();
    return rows.isNotEmpty ? rows.first : null;
  }

  Future<List<MemoryRow>> getByProjectId(String projectId) async {
    return await (_db.select(_db.memories)
          ..where((t) => t.projectId.equals(projectId))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.importance, mode: OrderingMode.desc)
          ]))
        .get();
  }

  Future<List<MemoryRow>> search(
    String query, {
    String? projectId,
    int limit = 5,
  }) async {
    final pattern = '%$query%';
    final queryBuilder = _db.select(_db.memories)
      ..orderBy([
        (t) => OrderingTerm(expression: t.importance, mode: OrderingMode.desc)
      ])
      ..limit(limit);

    if (projectId != null) {
      queryBuilder.where((t) =>
          t.projectId.equals(projectId) &
          (t.content.like(pattern) | t.keywords.like(pattern)));
    } else {
      queryBuilder
          .where((t) => t.content.like(pattern) | t.keywords.like(pattern));
    }

    return await queryBuilder.get();
  }

  Future<List<MemoryRow>> searchGlobal(String query, {int limit = 5}) async {
    final pattern = '%$query%';
    return await (_db.select(_db.memories)
          ..where((t) => t.content.like(pattern) | t.keywords.like(pattern))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.importance, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  Future<List<MemoryRow>> getRecent(String? projectId, {int limit = 10}) async {
    final queryBuilder = _db.select(_db.memories)
      ..orderBy([
        (t) =>
            OrderingTerm(expression: t.lastAccessedAt, mode: OrderingMode.desc)
      ])
      ..limit(limit);

    if (projectId != null) {
      queryBuilder.where((t) => t.projectId.equals(projectId));
    }

    return await queryBuilder.get();
  }

  Future<List<MemoryRow>> getImportant(
    String? projectId, {
    double minImportance = 0.5,
    int limit = 20,
  }) async {
    final queryBuilder = _db.select(_db.memories)
      ..where((t) => t.importance.isBiggerOrEqualValue(minImportance))
      ..orderBy([
        (t) => OrderingTerm(expression: t.importance, mode: OrderingMode.desc)
      ])
      ..limit(limit);

    if (projectId != null) {
      queryBuilder.where((t) =>
          t.projectId.equals(projectId) &
          t.importance.isBiggerOrEqualValue(minImportance));
    }

    return await queryBuilder.get();
  }

  Future<void> deleteBySource(String source, String sourceId) async {
    await (_db.delete(_db.memories)
          ..where((t) => t.source.equals(source) & t.sourceId.equals(sourceId)))
        .go();
  }

  Future<void> deleteById(String id) async {
    await (_db.delete(_db.memories)..where((t) => t.id.equals(id))).go();
  }

  Future<void> deleteByProjectId(String projectId) async {
    await (_db.delete(_db.memories)
          ..where((t) => t.projectId.equals(projectId)))
        .go();
  }

  Future<void> updateImportance(String id, double importance) async {
    await (_db.update(_db.memories)..where((t) => t.id.equals(id))).write(
      MemoriesCompanion(importance: Value(importance)),
    );
  }

  Future<void> updateLastAccessedAt(String id) async {
    await (_db.update(_db.memories)..where((t) => t.id.equals(id))).write(
      MemoriesCompanion(lastAccessedAt: Value(DateTime.now())),
    );
  }

  Future<List<MemoryRow>> getStale({
    Duration staleThreshold = const Duration(days: 30),
    double currentImportance = 0.5,
    int limit = 100,
  }) async {
    final cutoff = DateTime.now().subtract(staleThreshold);
    return await (_db.select(_db.memories)
          ..where((t) =>
              t.lastAccessedAt.isSmallerOrEqualValue(cutoff) &
              t.importance.isBiggerOrEqualValue(currentImportance))
          ..limit(limit))
        .get();
  }

  Future<List<MemoryRow>> getAll() async {
    return await (_db.select(_db.memories)
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc)
          ]))
        .get();
  }

  Future<void> updateContent(String id, String content) async {
    await (_db.update(_db.memories)..where((t) => t.id.equals(id))).write(
      MemoriesCompanion(content: Value(content)),
    );
  }

  Future<List<MemoryRow>> selectWithoutEmbedding() async {
    return await (_db.select(_db.memories)
          ..where((t) => t.embeddingJson.isNull()))
        .get();
  }

  Future<List<MemoryRow>> getAllWithEmbedding() async {
    return await (_db.select(_db.memories)
          ..where((t) => t.embeddingJson.isNotNull()))
        .get();
  }

  Future<void> updateEmbeddingJson(String id, String json) async {
    await (_db.update(_db.memories)..where((t) => t.id.equals(id))).write(
      MemoriesCompanion(embeddingJson: Value(json)),
    );
  }
}
