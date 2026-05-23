import '../../database/database.dart';
import '../../services/diff_service.dart';
import '../../services/document_service.dart';

class DocumentRepository {
  final DocumentService _documentService;

  DocumentRepository({required DocumentService documentService})
      : _documentService = documentService;

  Future<String> createDocument(
    String projectId,
    String displayName,
    String content,
  ) =>
      _documentService.createDocument(projectId, displayName, content);

  Future<DiffResult> updateDocument(
    String projectId,
    String docId,
    String content,
  ) =>
      _documentService.updateDocument(projectId, docId, content);

  Future<String> readDocument(String projectId, String docId) =>
      _documentService.readDocument(projectId, docId);

  Future<String> getDisplayName(String docId) =>
      _documentService.getDisplayName(docId);

  Future<List<DocumentMetaRow>> listDocumentMetas(String projectId) =>
      _documentService.listDocumentMetas(projectId);

  Future<String> buildDocumentIndex(String projectId) =>
      _documentService.buildDocumentIndex(projectId);

  Future<void> deleteDocument(String projectId, String docId) =>
      _documentService.deleteDocument(projectId, docId);

  Future<void> renameDocument(
    String projectId,
    String docId,
    String newDisplayName,
  ) =>
      _documentService.renameDocument(projectId, docId, newDisplayName);

  Future<List<DocumentSearchResult>> searchDocumentsByContent({
    required String projectId,
    required String keyword,
  }) =>
      _documentService.searchDocumentsByContent(
        projectId: projectId,
        keyword: keyword,
      );

  Future<String> getSnapshot(
    String projectId,
    String docId,
    String timestamp,
  ) =>
      _documentService.getSnapshot(projectId, docId, timestamp);

  Future<List<String>> listSnapshots(String projectId, String docId) =>
      _documentService.listSnapshots(projectId, docId);

  Future<String> copyFileToProject(String projectId, String sourcePath) =>
      _documentService.copyFileToProject(projectId, sourcePath);

  DocumentChangedCallback? get onDocumentChanged =>
      _documentService.onDocumentChanged;

  set onDocumentChanged(DocumentChangedCallback? callback) =>
      _documentService.onDocumentChanged = callback;
}
