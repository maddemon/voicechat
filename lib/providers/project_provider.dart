import 'package:flutter/foundation.dart';
import '../domain/models/project.dart';
import '../data/repositories/project_repository.dart';

class ProjectProvider extends ChangeNotifier {
  final ProjectRepository _repository;

  List<Project> _projects = [];
  Project? _currentProject;
  bool _isLoading = false;

  static final Project _defaultProject = Project(
    name: '当前对话',
    systemPrompt: '',
  );

  ProjectProvider({required ProjectRepository repository})
      : _repository = repository;

  List<Project> get projects => _projects;
  Project? get currentProject => _currentProject;
  bool get isLoading => _isLoading;

  Project get effectiveProject => _currentProject ?? _defaultProject;

  bool get isDefaultProject => _currentProject == null;

  Future<void> loadProjects() async {
    _isLoading = true;
    notifyListeners();

    try {
      _projects = await _repository.getAll();
      if (_currentProject == null && _projects.isNotEmpty) {
        _currentProject = _projects.first;
      }
    } catch (e) {
      debugPrint('Failed to load projects: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<Project> createProject(CreateProjectInput input) async {
    final project = await _repository.create(input);
    _projects.add(project);
    _currentProject = project;
    notifyListeners();
    return project;
  }

  void setCurrentProject(Project? project) {
    _currentProject = project;
    notifyListeners();
  }

  void clearCurrentProject() {
    _currentProject = null;
    notifyListeners();
  }

  Future<void> deleteProject(String id) async {
    await _repository.delete(id);
    _projects.removeWhere((p) => p.id == id);
    if (_currentProject?.id == id) {
      _currentProject = _projects.isNotEmpty ? _projects.first : null;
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
      if (_currentProject?.id == id) {
        _currentProject = _projects[index];
      }
    }
    notifyListeners();
  }

  Future<void> addDocument(String projectId, String documentPath) async {
    await _repository.addDocument(projectId, documentPath);
    final index = _projects.indexWhere((p) => p.id == projectId);
    if (index != -1) {
      final project = _projects[index];
      final updatedDocs = [...project.documents, documentPath];
      _projects[index] = project.copyWith(documents: updatedDocs);
      if (_currentProject?.id == projectId) {
        _currentProject = _projects[index];
      }
      notifyListeners();
    }
  }

  Future<void> removeDocument(String projectId, String documentPath) async {
    await _repository.removeDocument(projectId, documentPath);
    final index = _projects.indexWhere((p) => p.id == projectId);
    if (index != -1) {
      final project = _projects[index];
      final updatedDocs = project.documents.where((d) => d != documentPath).toList();
      _projects[index] = project.copyWith(documents: updatedDocs);
      if (_currentProject?.id == projectId) {
        _currentProject = _projects[index];
      }
      notifyListeners();
    }
  }
}