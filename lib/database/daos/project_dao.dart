import '../database.dart';
import '../tables.dart';
import '../../domain/models/project.dart';

class ProjectDao {
  final AppDatabase _db;

  ProjectDao(this._db);

  Future<Project> create(CreateProjectInput input) async {
    return Project(
      name: input.name,
      systemPrompt: input.systemPrompt ?? '',
      model: input.model ?? 'deepseek-chat',
      temperature: input.temperature ?? 0.7,
    );
  }

  Future<List<Project>> getAll() async {
    return [];
  }

  Future<Project?> getById(String id) async {
    return null;
  }

  Future<void> update(String id, {
    String? name,
    String? systemPrompt,
    String? model,
    double? temperature,
  }) async {}

  Future<void> delete(String id) async {}
}