import 'package:flutter/foundation.dart';
import '../domain/models/project.dart';
import '../data/repositories/project_repository.dart';
import '../utils/document_path_resolver.dart';

class ProjectProvider extends ChangeNotifier {
  final ProjectRepository _repository;
  final DocumentPathResolver _pathResolver = DocumentPathResolver();

  static const String _defaultProjectName = '默认';

  List<Project> _projects = [];
  Project _currentProject = Project(
    id: Project.defaultId,
    name: '默认',
    systemPrompt: '',
  );
  bool _isLoading = false;

  DocumentPathResolver get pathResolver => _pathResolver;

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
  }) async {
    await _repository.update(id, name: name, systemPrompt: systemPrompt);
    final index = _projects.indexWhere((p) => p.id == id);
    if (index != -1) {
      _projects[index] = _projects[index].copyWith(
        name: name,
        systemPrompt: systemPrompt,
        documents: documents,
      );
      if (_currentProject.id == id) {
        _currentProject = _projects[index];
      }
    }
    notifyListeners();
  }

  Future<void> addDocument(String projectId, String sourcePath) async {
    final relativePath =
        await _pathResolver.copyFileToProject(projectId, sourcePath);
    await _repository.addDocument(projectId, relativePath);
    final index = _projects.indexWhere((p) => p.id == projectId);
    if (index != -1) {
      final project = _projects[index];
      final updatedDocs = [...project.documents, relativePath];
      _projects[index] = project.copyWith(documents: updatedDocs);
      if (_currentProject.id == projectId) {
        _currentProject = _projects[index];
      }
      notifyListeners();
    }
  }

  Future<void> removeDocument(String projectId, String relativePath) async {
    await _pathResolver.deleteDocumentFile(relativePath);
    await _repository.removeDocument(projectId, relativePath);
    final index = _projects.indexWhere((p) => p.id == projectId);
    if (index != -1) {
      final project = _projects[index];
      final updatedDocs =
          project.documents.where((d) => d != relativePath).toList();
      _projects[index] = project.copyWith(documents: updatedDocs);
      if (_currentProject.id == projectId) {
        _currentProject = _projects[index];
      }
      notifyListeners();
    }
  }
}
