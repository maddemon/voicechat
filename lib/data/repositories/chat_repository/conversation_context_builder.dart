import 'package:voicechat_app/config/model_registry.dart';

import '../../../database/daos/chat_dao.dart';
import '../../../domain/models/message.dart';
import '../../../domain/models/project.dart';
import '../../../services/document_service.dart';
import '../../../services/memory_service.dart';
import '../../../utils/context_budget.dart';

class ContextInjectionResult {
  final String? documentIndex;
  final String? memoryContext;
  final String? otherChatSummaries;
  const ContextInjectionResult({
    this.documentIndex,
    this.memoryContext,
    this.otherChatSummaries,
  });
}

class ConversationContextBuilder {
  final DocumentService _documentService;
  final MemoryService _memoryService;
  final ChatDao _chatDao;

  ConversationContextBuilder({
    required DocumentService documentService,
    required MemoryService memoryService,
    required ChatDao chatDao,
  })  : _documentService = documentService,
        _memoryService = memoryService,
        _chatDao = chatDao;

  Future<List<String>> getDocumentDisplayNames(Project project) async {
    if (project.documents.isEmpty) return [];
    try {
      final metas = await _documentService.listDocumentMetas(project.id);
      return metas.map((m) => m.displayName ?? m.id).toList();
    } catch (_) {
      return project.documents;
    }
  }

  Future<ContextInjectionResult> buildContextInjections({
    required Project project,
    required String userMessage,
    required String model,
    required List<ChatMessage> history,
    String? currentChatId,
  }) async {
    String? documentIndex;
    String? memoryContext;
    String? otherChatSummaries;

    try {
      documentIndex = await _documentService.buildDocumentIndex(project.id);
    } catch (_) {}

    try {
      final projectMemories =
          await _memoryService.search(project.id, userMessage);
      final globalMemories = await _memoryService.searchGlobal(userMessage);
      final allContents = <String>[];
      for (final m in globalMemories) {
        allContents.add(m.content);
      }
      for (final m in projectMemories) {
        allContents.add(m.content);
      }
      if (allContents.isNotEmpty) {
        memoryContext = allContents.toSet().toList().join('\n');
      }
    } catch (_) {}

    try {
      final summaries = await _chatDao.getSummariesByProject(project.id);
      if (summaries.isNotEmpty) {
        final filtered = currentChatId != null ? summaries : summaries;
        otherChatSummaries =
            filtered.map((s) => '${s.title}: ${s.summary}').join('\n');
      }
    } catch (_) {}

    if (documentIndex != null ||
        memoryContext != null ||
        otherChatSummaries != null) {
      final budget = ContextBudget(
        modelInfo: ModelRegistry.get(model),
      );
      final result = budget.allocate(
        documentIndex: documentIndex ?? '',
        memoryContext: memoryContext ?? '',
        otherChatSummaries: otherChatSummaries ?? '',
        historyTokens: history.length * 50,
      );
      documentIndex = result.documentIndex;
      memoryContext = result.memoryContext;
      otherChatSummaries = result.otherChatSummaries;
    }

    return ContextInjectionResult(
      documentIndex: documentIndex,
      memoryContext: memoryContext,
      otherChatSummaries: otherChatSummaries,
    );
  }
}
