import 'package:drift/drift.dart';

import '../database/daos/favorite_dao.dart';
import '../database/database.dart';
import '../domain/models/favorite.dart';

class FavoriteService {
  final FavoriteDao _dao;

  FavoriteService({required FavoriteDao dao}) : _dao = dao;

  Future<void> addFavorite({
    required String? projectId,
    required String summary,
    required String content,
    String? sourceMessageId,
  }) async {
    final favorite = Favorite(
      projectId: projectId,
      summary: summary,
      content: content,
      sourceMessageId: sourceMessageId,
    );

    await _dao.create(FavoritesCompanion.insert(
      id: favorite.id,
      projectId: Value(favorite.projectId),
      summary: favorite.summary,
      content: favorite.content,
      sourceMessageId: Value(favorite.sourceMessageId),
      createdAt: favorite.createdAt,
    ));
  }

  Future<void> deleteById(String id) async {
    await _dao.deleteById(id);
  }

  Future<List<FavoriteRow>> getByProjectId(String? projectId,
      {int limit = 100}) async {
    return await _dao.getByProjectId(projectId, limit: limit);
  }

  Future<List<FavoriteRow>> search(String query, {int limit = 100}) async {
    return await _dao.search(query, limit: limit);
  }

  Future<List<FavoriteRow>> getAll({int limit = 100}) async {
    return await _dao.getAll(limit: limit);
  }

  Future<FavoriteRow?> getById(String id) async {
    return await _dao.getById(id);
  }

  static String truncateSummary(String content, {int maxLength = 100}) {
    if (content.length <= maxLength) return content;
    return '${content.substring(0, maxLength)}...';
  }
}
