import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import '../domain/models/project.dart';
import '../domain/models/scene_template.dart';
import '../data/repositories/project_repository.dart';
import '../services/document_service.dart';

class ProjectProvider extends ChangeNotifier {
  final ProjectRepository _repository;

  static const String _defaultProjectName = '默认';

  List<Project> _projects = [];
  Project _currentProject = Project(
    id: Project.defaultId,
    name: '默认',
    systemPrompt: '',
  );
  bool _isLoading = false;

  ProjectProvider({required ProjectRepository repository})
      : _repository = repository;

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
    final documentService = GetIt.instance<DocumentService>();
    final docId =
        await documentService.copyFileToProject(projectId, sourcePath);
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
    final documentService = GetIt.instance<DocumentService>();
    await documentService.deleteDocument(projectId, docId);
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
}
