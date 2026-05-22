import 'dart:io';

import 'package:uuid/uuid.dart';

import '../database/database.dart';
import '../database/daos/document_meta_dao.dart';
import '../utils/document_path_resolver.dart';
import 'diff_service.dart';

typedef DocumentChangedCallback = void Function();

class DocumentSearchResult {
  final String documentId;
  final String displayName;
  final String matchedLine;
  final int matchPosition;

  const DocumentSearchResult({
    required this.documentId,
    required this.displayName,
    required this.matchedLine,
    required this.matchPosition,
  });
}

class DocumentService {
  final DocumentPathResolver _pathResolver;
  final DiffService _diffService;
  final DocumentMetaDao _metaDao;
  DocumentChangedCallback? onDocumentChanged;

  DocumentService({
    required DocumentPathResolver pathResolver,
    required DocumentMetaDao metaDao,
    DiffService? diffService,
  })  : _pathResolver = pathResolver,
        _metaDao = metaDao,
        _diffService = diffService ?? DiffService();

  Future<String> createDocument(
    String projectId,
    String displayName,
    String content,
  ) async {
    final docId = const Uuid().v4();
    final physicalFilename = '$docId.md';
    final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
    final file = File('${docDir.path}/$physicalFilename');
    if (await file.exists()) {
      throw Exception('文档ID冲突: $docId');
    }
    await file.writeAsString(content);
    await _metaDao.createWithId(
      id: docId,
      projectId: projectId,
      filename: physicalFilename,
      displayName: displayName,
    );
    onDocumentChanged?.call();
    return docId;
  }

  Future<DiffResult> updateDocument(
    String projectId,
    String docId,
    String content,
  ) async {
    final meta = await _metaDao.getById(docId);
    if (meta == null) {
      throw Exception('文档不存在: $docId');
    }
    final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
    final file = File('${docDir.path}/${meta.filename}');

    String oldContent = '';
    if (await file.exists()) {
      oldContent = await file.readAsString();
      await _saveSnapshot(projectId, meta.filename, oldContent);
    }

    final diffResult = _diffService.computeDiff(oldContent, content);
    await file.writeAsString(content);
    onDocumentChanged?.call();
    return diffResult;
  }

  Future<String> readDocument(String projectId, String docId) async {
    final meta = await _metaDao.getById(docId);
    if (meta == null) {
      throw Exception('文档不存在: $docId');
    }
    final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
    final file = File('${docDir.path}/${meta.filename}');
    if (!await file.exists()) {
      throw Exception('文档文件不存在: ${meta.filename}');
    }
    return await file.readAsString();
  }

  Future<String> getDisplayName(String docId) async {
    final meta = await _metaDao.getById(docId);
    return meta?.displayName ?? docId;
  }

  Future<List<DocumentMetaRow>> listDocumentMetas(String projectId) async {
    return await _metaDao.getByProjectId(projectId);
  }

  Future<String> buildDocumentIndex(String projectId) async {
    final metas = await _metaDao.getByProjectId(projectId);
    if (metas.isEmpty) return '';
    final lines = <String>[];
    for (final meta in metas) {
      final name = meta.displayName ?? meta.id;
      final summary = meta.summary;
      if (summary != null && summary.isNotEmpty) {
        lines.add('$name: $summary');
      } else {
        lines.add(name);
      }
    }
    return lines.join('\n');
  }

  Future<void> deleteDocument(String projectId, String docId) async {
    final meta = await _metaDao.getById(docId);
    if (meta != null) {
      final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
      final file = File('${docDir.path}/${meta.filename}');
      if (await file.exists()) {
        await file.delete();
      }
      await _metaDao.delete(docId);
    }
    onDocumentChanged?.call();
  }

  Future<void> renameDocument(
    String projectId,
    String docId,
    String newDisplayName,
  ) async {
    await _metaDao.updateDisplayName(docId, newDisplayName);
    onDocumentChanged?.call();
  }

  Future<List<DocumentSearchResult>> searchDocumentsByContent({
    required String projectId,
    required String keyword,
  }) async {
    final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
    if (!await docDir.exists()) return [];

    final metas = await _metaDao.getByProjectId(projectId);
    final metaById = <String, DocumentMetaRow>{};
    for (final m in metas) {
      metaById[m.filename] = m;
    }

    final results = <DocumentSearchResult>[];
    await for (final entity in docDir.list()) {
      if (entity is File && entity.path.endsWith('.md')) {
        final physicalName = entity.uri.pathSegments.last;
        final meta = metaById[physicalName];
        if (meta == null) continue;
        try {
          final content = await entity.readAsString();
          final matchIndex = content.indexOf(keyword);
          if (matchIndex >= 0) {
            final lineStart = content.lastIndexOf('\n', matchIndex);
            final lineEnd = content.indexOf('\n', matchIndex);
            final line = content
                .substring(
                  lineStart >= 0 ? lineStart + 1 : 0,
                  lineEnd >= 0 ? lineEnd : content.length,
                )
                .trim();
            results.add(DocumentSearchResult(
              documentId: meta.id,
              displayName: meta.displayName ?? meta.id,
              matchedLine: line,
              matchPosition: matchIndex,
            ));
          }
        } catch (_) {}
      }
    }
    return results;
  }

  Future<String> getSnapshot(
    String projectId,
    String docId,
    String timestamp,
  ) async {
    final meta = await _metaDao.getById(docId);
    if (meta == null) {
      throw Exception('文档不存在: $docId');
    }
    final versionsDir = await _getVersionsDir(projectId);
    final snapshotFile =
        File('${versionsDir.path}/${meta.filename}_$timestamp.md');
    if (!await snapshotFile.exists()) {
      throw Exception('快照不存在: $timestamp');
    }
    return await snapshotFile.readAsString();
  }

  Future<List<String>> listSnapshots(String projectId, String docId) async {
    final meta = await _metaDao.getById(docId);
    if (meta == null) return [];
    final versionsDir = await _getVersionsDir(projectId);
    if (!await versionsDir.exists()) return [];
    final physicalName = meta.filename;
    final snapshots = <String>[];
    await for (final entity in versionsDir.list()) {
      if (entity is File) {
        final name = entity.uri.pathSegments.last;
        if (name.startsWith('${physicalName}_') && name.endsWith('.md')) {
          final ts = name.substring(
            physicalName.length + 1,
            name.length - 3,
          );
          snapshots.add(ts);
        }
      }
    }
    return snapshots..sort();
  }

  Future<String> copyFileToProject(
    String projectId,
    String sourcePath,
  ) async {
    final docId = const Uuid().v4();
    final physicalFilename = '$docId.md';
    final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
    final sourceFile = File(sourcePath);
    final originalName = sourceFile.uri.pathSegments.last;
    final displayName = originalName.endsWith('.md')
        ? originalName.substring(0, originalName.length - 3)
        : originalName;

    final destFile = File('${docDir.path}/$physicalFilename');
    await sourceFile.copy(destFile.path);

    await _metaDao.createWithId(
      id: docId,
      projectId: projectId,
      filename: physicalFilename,
      displayName: displayName,
    );

    onDocumentChanged?.call();
    return docId;
  }

  Future<void> _saveSnapshot(
    String projectId,
    String physicalFilename,
    String content,
  ) async {
    final versionsDir = await _getVersionsDir(projectId);
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final snapshotFile =
        File('${versionsDir.path}/${physicalFilename}_$timestamp.md');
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
}
