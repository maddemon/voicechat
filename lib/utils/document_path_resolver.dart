import 'dart:io';
import 'package:path_provider/path_provider.dart';

class DocumentPathResolver {
  static const String _projectsDir = 'projects';
  static const String _documentsDir = 'documents';

  Future<String> getAppDataDir() async {
    final dir = await getApplicationDocumentsDirectory();
    return dir.path;
  }

  Future<Directory> getProjectDocumentsDir(String projectId) async {
    final appDataDir = await getAppDataDir();
    final projectDir =
        Directory('$appDataDir/$_projectsDir/$projectId/$_documentsDir');
    if (!await projectDir.exists()) {
      await projectDir.create(recursive: true);
    }
    return projectDir;
  }

  Future<String> copyFileToProject(String projectId, String sourcePath) async {
    final docDir = await getProjectDocumentsDir(projectId);
    final sourceFile = File(sourcePath);
    final originalName = sourceFile.uri.pathSegments.last;
    final safeName = _sanitizeFileName(originalName);
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final fileName = 'doc_${timestamp}_$safeName';

    final destFile = File('${docDir.path}/$fileName');
    await sourceFile.copy(destFile.path);

    return '$_projectsDir/$projectId/$_documentsDir/$fileName';
  }

  Future<String> getDocumentFullPath(String relativePath) async {
    final appDataDir = await getAppDataDir();
    return '$appDataDir/$relativePath';
  }

  Future<void> deleteDocumentFile(String relativePath) async {
    final fullPath = await getDocumentFullPath(relativePath);
    final file = File(fullPath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  String _sanitizeFileName(String name) {
    return name.replaceAll(RegExp(r'[^\w\s.-]'), '_');
  }
}
