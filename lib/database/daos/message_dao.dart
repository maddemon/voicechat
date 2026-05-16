import '../database.dart';
import '../../domain/models/message.dart';

class MessageDao {
  final AppDatabase _db;

  MessageDao(this._db);

  Future<ChatMessage> insert(ChatMessage message) async {
    return message;
  }

  Future<List<ChatMessage>> getByProjectId(
    String projectId, {
    int limit = 50,
    int offset = 0,
  }) async {
    return [];
  }

  Future<List<ChatMessage>> getLastN(String projectId, int n) async {
    return [];
  }

  Future<void> deleteByProjectId(String projectId) async {}
}