import 'package:drift/drift.dart';

import '../database.dart';

class FavoriteDao {
  final AppDatabase _db;

  FavoriteDao(this._db);

  Future<void> create(FavoritesCompanion favorite) async {
    await _db.into(_db.favorites).insert(favorite);
  }

  Future<void> createBatch(List<FavoritesCompanion> favorites) async {
    await _db.batch((b) {
      b.insertAll(_db.favorites, favorites);
    });
  }

  Future<FavoriteRow?> getById(String id) async {
    final rows =
        await (_db.select(_db.favorites)..where((t) => t.id.equals(id))).get();
    return rows.isNotEmpty ? rows.first : null;
  }

  Future<List<FavoriteRow>> getByProjectId(String? projectId,
      {int limit = 100}) async {
    final queryBuilder = _db.select(_db.favorites)
      ..orderBy([
        (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc)
      ])
      ..limit(limit);

    if (projectId != null) {
      queryBuilder.where((t) => t.projectId.equals(projectId));
    }

    return await queryBuilder.get();
  }

  Future<List<FavoriteRow>> search(String query, {int limit = 100}) async {
    final pattern = '%$query%';
    return await (_db.select(_db.favorites)
          ..where((t) => t.summary.like(pattern) | t.content.like(pattern))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  Future<void> deleteById(String id) async {
    await (_db.delete(_db.favorites)..where((t) => t.id.equals(id))).go();
  }

  Future<void> deleteByProjectId(String projectId) async {
    await (_db.delete(_db.favorites)
          ..where((t) => t.projectId.equals(projectId)))
        .go();
  }

  Future<List<FavoriteRow>> getAll({int limit = 100}) async {
    return await (_db.select(_db.favorites)
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }
}
