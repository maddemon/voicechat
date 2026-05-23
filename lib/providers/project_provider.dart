import 'package:flutter/foundation.dart';
import '../database/database.dart';
import '../domain/models/project.dart';
import '../domain/models/scene_template.dart';
import '../data/repositories/project_repository.dart';
import '../data/repositories/document_repository.dart';
import '../services/diff_service.dart';
import '../services/document_service.dart';

class ProjectProvider extends ChangeNotifier {
  final ProjectRepository _repository;
  final DocumentRepository _documentRepository;

  static const String _defaultProjectName = '默认';

  List<Project> _projects = [];
  Project _currentProject = Project(
    id: Project.defaultId,
    name: '默认',
    systemPrompt: '',
  );
  bool _isLoading = false;

  ProjectProvider({
    required ProjectRepository repository,
    required DocumentRepository documentRepository,
  })  : _repository = repository,
        _documentRepository = documentRepository;

  List<Project> get projects => _projects;
  Project get currentProject => _currentProject;
  bool get isLoading => _isLoading;

  bool get hasProject => !_currentProject.isDefault;

  Future<void> loadProjects() async {
    _isLoading = true;
    notifyListeners();

    try {
      _projects = await _repository.getAll();
      await _ensureDefaultProject();
      if (_currentProject.isDefault) {
        _syncCurrentFromProjects();
      }
    } catch (e) {
      debugPrint('Failed to load projects: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> _ensureDefaultProject() async {
    final exists = _projects.any((p) => p.isDefault);
    if (!exists) {
      final defaultProject = Project(
        id: Project.defaultId,
        name: _defaultProjectName,
        systemPrompt: '',
      );
      try {
        await _repository.createWithId(defaultProject);
        _projects.add(defaultProject);
      } catch (e) {
        debugPrint('Failed to create default project: $e');
      }
    }
  }

  void _syncCurrentFromProjects() {
    final synced = _projects.where((p) => p.id == _currentProject.id);
    if (synced.isNotEmpty) {
      _currentProject = synced.first;
    }
  }

  Future<Project> createProject(CreateProjectInput input) async {
    final project = await _repository.create(input);
    _projects.add(project);
    _currentProject = project;
    notifyListeners();
    return project;
  }

  void setCurrentProject(Project project) {
    _currentProject = project;
    notifyListeners();
  }

  void clearCurrentProject() {
    final defaultInList = _projects.where((p) => p.isDefault);
    _currentProject =
        defaultInList.isNotEmpty ? defaultInList.first : _currentProject;
    if (_currentProject.isDefault && defaultInList.isEmpty) {
      _currentProject = Project(
        id: Project.defaultId,
        name: _defaultProjectName,
        systemPrompt: '',
      );
    }
    notifyListeners();
  }

  Future<void> deleteProject(String id) async {
    await _repository.delete(id);
    _projects.removeWhere((p) => p.id == id);
    if (_currentProject.id == id) {
      _currentProject = _projects.isNotEmpty
          ? _projects.first
          : Project(
              id: Project.defaultId,
              name: _defaultProjectName,
              systemPrompt: '',
            );
    }
    notifyListeners();
  }

  Future<void> updateProject({
    required String id,
    String? name,
    String? systemPrompt,
    List<String>? documents,
    SceneType? sceneType,
    Map<String, String>? promptFields,
  }) async {
    await _repository.update(
      id,
      name: name,
      systemPrompt: systemPrompt,
      documents: documents,
      sceneType: sceneType,
      promptFields: promptFields,
    );
    final index = _projects.indexWhere((p) => p.id == id);
    if (index != -1) {
      _projects[index] = _projects[index].copyWith(
        name: name,
        systemPrompt: systemPrompt,
        documents: documents,
        sceneType: sceneType,
        promptFields: promptFields,
      );
      if (_currentProject.id == id) {
        _currentProject = _projects[index];
      }
    }
    notifyListeners();
  }

  Future<void> addDocument(String projectId, String sourcePath) async {
    final docId =
        await _documentRepository.copyFileToProject(projectId, sourcePath);
    await _repository.addDocument(projectId, docId);
    final index = _projects.indexWhere((p) => p.id == projectId);
    if (index != -1) {
      final project = _projects[index];
      final updatedDocs = [...project.documents, docId];
      _projects[index] = project.copyWith(documents: updatedDocs);
      if (_currentProject.id == projectId) {
        _currentProject = _projects[index];
      }
      notifyListeners();
    }
  }

  Future<void> removeDocument(String projectId, String docId) async {
    await _documentRepository.deleteDocument(projectId, docId);
    await _repository.removeDocument(projectId, docId);
    final index = _projects.indexWhere((p) => p.id == projectId);
    if (index != -1) {
      final project = _projects[index];
      final updatedDocs = project.documents.where((d) => d != docId).toList();
      _projects[index] = project.copyWith(documents: updatedDocs);
      if (_currentProject.id == projectId) {
        _currentProject = _projects[index];
      }
      notifyListeners();
    }
  }

  Future<Map<String, String>> loadDocDisplayNames(String projectId) async {
    final metas = await _documentRepository.listDocumentMetas(projectId);
    final names = <String, String>{};
    for (final meta in metas) {
      names[meta.id] = meta.displayName ?? meta.id;
    }
    return names;
  }

  Future<List<DocumentMetaRow>> listDocumentMetas(String projectId) =>
      _documentRepository.listDocumentMetas(projectId);

  Future<void> renameDocument(
    String projectId,
    String docId,
    String newDisplayName,
  ) =>
      _documentRepository.renameDocument(projectId, docId, newDisplayName);

  Future<List<DocumentSearchResult>> searchDocumentsByContent({
    required String projectId,
    required String keyword,
  }) =>
      _documentRepository.searchDocumentsByContent(
        projectId: projectId,
        keyword: keyword,
      );

  Future<List<String>> listSnapshots(String projectId, String docId) =>
      _documentRepository.listSnapshots(projectId, docId);

  Future<String> getSnapshot(
    String projectId,
    String docId,
    String timestamp,
  ) =>
      _documentRepository.getSnapshot(projectId, docId, timestamp);

  Future<String> readDocument(String projectId, String docId) =>
      _documentRepository.readDocument(projectId, docId);

  Future<String> getDisplayName(String docId) =>
      _documentRepository.getDisplayName(docId);

  Future<DiffResult> updateDocument(
    String projectId,
    String docId,
    String content,
  ) =>
      _documentRepository.updateDocument(projectId, docId, content);

  DocumentChangedCallback? get onDocumentChanged =>
      _documentRepository.onDocumentChanged;

  set onDocumentChanged(DocumentChangedCallback? callback) =>
      _documentRepository.onDocumentChanged = callback;
}
