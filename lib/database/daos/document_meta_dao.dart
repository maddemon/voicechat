import 'package:uuid/uuid.dart';
import 'package:drift/drift.dart';

import '../database.dart';

class DocumentMetaDao {
  final AppDatabase _db;

  DocumentMetaDao(this._db);

  Future<List<DocumentMetaRow>> getByProjectId(String projectId) async {
    return await (_db.select(_db.documentMetas)
          ..where((t) => t.projectId.equals(projectId)))
        .get();
  }

  Future<List<DocumentMetaRow>> searchByProjectId(
      String projectId, String query) async {
    final pattern = '%$query%';
    return await (_db.select(_db.documentMetas)
          ..where((t) =>
              t.projectId.equals(projectId) &
              (t.filename.like(pattern) | t.summary.like(pattern)))
          ..orderBy([
            (t) => OrderingTerm(
                expression: t.lastModified, mode: OrderingMode.desc)
          ]))
        .get();
  }

  Future<DocumentMetaRow> create({
    required String projectId,
    required String filename,
    String? summary,
  }) async {
    final now = DateTime.now();
    final id = const Uuid().v4();
    await _db.into(_db.documentMetas).insert(
          DocumentMetasCompanion.insert(
            id: id,
            projectId: projectId,
            filename: filename,
            summary: Value(summary),
            lastModified: now,
            createdAt: now,
          ),
        );
    return DocumentMetaRow(
      id: id,
      projectId: projectId,
      filename: filename,
      summary: summary,
      lastModified: now,
      createdAt: now,
    );
  }

  Future<void> updateSummary(String id, String summary) async {
    await (_db.update(_db.documentMetas)..where((t) => t.id.equals(id))).write(
      DocumentMetasCompanion(
        summary: Value(summary),
        lastModified: Value(DateTime.now()),
      ),
    );
  }

  Future<void> delete(String id) async {
    await (_db.delete(_db.documentMetas)..where((t) => t.id.equals(id))).go();
  }

  Future<void> deleteByProjectId(String projectId) async {
    await (_db.delete(_db.documentMetas)
          ..where((t) => t.projectId.equals(projectId)))
        .go();
  }
}
