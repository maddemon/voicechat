import 'dart:io';

import '../utils/document_path_resolver.dart';
import 'diff_service.dart';

typedef DocumentChangedCallback = void Function();

class DocumentService {
  final DocumentPathResolver _pathResolver;
  final DiffService _diffService;
  DocumentChangedCallback? onDocumentChanged;

  DocumentService({
    required DocumentPathResolver pathResolver,
    DiffService? diffService,
  })  : _pathResolver = pathResolver,
        _diffService = diffService ?? DiffService();

  Future<String> createDocument(
    String projectId,
    String filename,
    String content,
  ) async {
    final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
    final sanitized = _sanitizeFilename(filename);
    final file = File('${docDir.path}/$sanitized');
    if (await file.exists()) {
      throw Exception('文档已存在: $sanitized');
    }
    await file.writeAsString(content);
    onDocumentChanged?.call();
    return 'projects/$projectId/documents/$sanitized';
  }

  Future<DiffResult> updateDocument(
    String projectId,
    String filename,
    String content,
  ) async {
    final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
    final sanitized = _sanitizeFilename(filename);
    final file = File('${docDir.path}/$sanitized');

    String oldContent = '';
    if (await file.exists()) {
      oldContent = await file.readAsString();
      await _saveSnapshot(projectId, sanitized, oldContent);
    }

    final diffResult = _diffService.computeDiff(oldContent, content);
    await file.writeAsString(content);
    onDocumentChanged?.call();
    return diffResult;
  }

  Future<String> readDocument(String projectId, String filename) async {
    final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
    final sanitized = _sanitizeFilename(filename);
    final file = File('${docDir.path}/$sanitized');
    if (!await file.exists()) {
      throw Exception('文档不存在: $sanitized');
    }
    return await file.readAsString();
  }

  Future<List<String>> listDocuments(String projectId) async {
    final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
    final files = <String>[];
    await for (final entity in docDir.list()) {
      if (entity is File && entity.path.endsWith('.md')) {
        files.add(entity.uri.pathSegments.last);
      }
    }
    return files..sort();
  }

  Future<void> deleteDocument(String projectId, String filename) async {
    final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
    final sanitized = _sanitizeFilename(filename);
    final file = File('${docDir.path}/$sanitized');
    if (await file.exists()) {
      await file.delete();
    }
    onDocumentChanged?.call();
  }

  Future<String> getSnapshot(
    String projectId,
    String filename,
    String timestamp,
  ) async {
    final versionsDir = await _getVersionsDir(projectId);
    final snapshotFile = File(
        '${versionsDir.path}/${_sanitizeFilename(filename)}_$timestamp.md');
    if (!await snapshotFile.exists()) {
      throw Exception('快照不存在: $timestamp');
    }
    return await snapshotFile.readAsString();
  }

  Future<List<String>> listSnapshots(String projectId, String filename) async {
    final versionsDir = await _getVersionsDir(projectId);
    if (!await versionsDir.exists()) return [];
    final sanitized = _sanitizeFilename(filename);
    final snapshots = <String>[];
    await for (final entity in versionsDir.list()) {
      if (entity is File) {
        final name = entity.uri.pathSegments.last;
        if (name.startsWith('${sanitized}_') && name.endsWith('.md')) {
          final ts = name.substring(
            sanitized.length + 1,
            name.length - 3,
          );
          snapshots.add(ts);
        }
      }
    }
    return snapshots..sort();
  }

  Future<void> _saveSnapshot(
    String projectId,
    String filename,
    String content,
  ) async {
    final versionsDir = await _getVersionsDir(projectId);
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final snapshotFile = File('${versionsDir.path}/${filename}_$timestamp.md');
    await snapshotFile.writeAsString(content);
  }

  Future<Directory> _getVersionsDir(String projectId) async {
    final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
    final versionsDir = Directory('${docDir.path}/.versions');
    if (!await versionsDir.exists()) {
      await versionsDir.create(recursive: true);
    }
    return versionsDir;
  }

  String _sanitizeFilename(String name) {
    var sanitized = name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
    sanitized = sanitized.trim();
    if (sanitized.isEmpty) {
      sanitized = 'untitled';
    }
    if (!sanitized.endsWith('.md')) {
      sanitized = '$sanitized.md';
    }
    return sanitized;
  }
}
