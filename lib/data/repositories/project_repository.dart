import '../../database/daos/project_dao.dart';
import '../../domain/models/project.dart';
import '../../domain/models/scene_template.dart';

class ProjectRepository {
  final ProjectDao _dao;

  ProjectRepository({required ProjectDao dao}) : _dao = dao;

  Future<Project> create(CreateProjectInput input) {
    return _dao.create(input);
  }

  Future<Project> createWithId(Project project) {
    return _dao.createWithId(project);
  }

  Future<List<Project>> getAll() {
    return _dao.getAll();
  }

  Future<Project?> getById(String id) {
    return _dao.getById(id);
  }

  Future<void> update(
    String id, {
    String? name,
    String? systemPrompt,
    List<String>? documents,
    SceneType? sceneType,
    Map<String, String>? promptFields,
  }) async {
    await _dao.update(
      id,
      name: name,
      systemPrompt: systemPrompt,
      documents: documents,
      sceneType: sceneType,
      promptFields: promptFields,
    );
  }

  Future<void> delete(String id) async {
    await _dao.deleteCascade(id);
  }

  Future<void> addDocument(String projectId, String documentPath) async {
    final project = await _dao.getById(projectId);
    if (project != null) {
      final updatedDocs = [...project.documents, documentPath];
      await _dao.update(projectId, documents: updatedDocs);
    }
  }

  Future<void> removeDocument(String projectId, String documentPath) async {
    final project = await _dao.getById(projectId);
    if (project != null) {
      final updatedDocs =
          project.documents.where((d) => d != documentPath).toList();
      await _dao.update(projectId, documents: updatedDocs);
    }
  }

  Future<void> updateSummary(String id, String summary) async {
    await _dao.updateSummary(id, summary);
  }
}
