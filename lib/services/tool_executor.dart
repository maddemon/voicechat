import 'dart:convert';

import '../data/repositories/project_repository.dart';
import '../domain/models/message.dart';
import '../domain/models/project.dart';
import '../domain/models/question_option.dart';
import '../services/document_service.dart';
import '../services/llm_client.dart';
import '../services/memory_service.dart';
import '../services/search_service.dart';

class ToolExecutionResult {
  final String toolCallId;
  final String toolName;
  final String result;
  final bool success;
  final DocumentChange? documentChange;
  final List<QuestionOption>? options;

  const ToolExecutionResult({
    required this.toolCallId,
    required this.toolName,
    required this.result,
    required this.success,
    this.documentChange,
    this.options,
  });

  String toReportLine(int index) => '[$index] $toolName: $result';

  String toSummary(Duration elapsed) {
    final elapsedStr = _formatElapsed(elapsed);
    if (!success) return '执行失败$elapsedStr';
    switch (toolName) {
      case 'web_search':
        return '搜索完成$elapsedStr';
      case 'read_document':
        return '读取完成${result.length}字$elapsedStr';
      case 'create_document':
        return '创建完成$elapsedStr';
      case 'update_document':
        return '修改完成$elapsedStr';
      case 'list_documents':
        return '列出文档完成$elapsedStr';
      case 'summarize_to_document':
        return '整理完成$elapsedStr';
      case 'search_memory':
        return '记忆搜索完成$elapsedStr';
      case 'add_to_favorites':
        return '已收藏$elapsedStr';
      case 'ask_question':
        return '已提问$elapsedStr';
      default:
        return '完成$elapsedStr';
    }
  }

  static String _formatElapsed(Duration elapsed) {
    if (elapsed.inMilliseconds < 1000) {
      return ' (${elapsed.inMilliseconds}ms)';
    }
    return ' (${(elapsed.inMilliseconds / 1000.0).toStringAsFixed(1)}s)';
  }
}

abstract class ToolExecutorBase {
  Future<List<ToolExecutionResult>> execute(
    Project project,
    List<CompletedToolCall> toolCalls,
  );

  String buildReport(List<ToolExecutionResult> results);
}

class ToolExecutor implements ToolExecutorBase {
  final SearchService _searchService;
  final DocumentService _documentService;
  final ProjectRepository _projectRepository;
  final MemoryService _memoryService;

  ToolExecutor({
    required SearchService searchService,
    required DocumentService documentService,
    required ProjectRepository projectRepository,
    required MemoryService memoryService,
  })  : _searchService = searchService,
        _documentService = documentService,
        _projectRepository = projectRepository,
        _memoryService = memoryService;

  @override
  Future<List<ToolExecutionResult>> execute(
    Project project,
    List<CompletedToolCall> toolCalls,
  ) async {
    final results = <ToolExecutionResult>[];
    for (final tc in toolCalls) {
      try {
        final args = jsonDecode(tc.arguments) as Map<String, dynamic>;
        if (tc.name == 'update_document') {
          final result = await _updateDocument(project, tc, args);
          results.add(result);
        } else if (tc.name == 'create_document') {
          final result = await _createDocument(project, tc, args);
          results.add(result);
        } else if (tc.name == 'summarize_to_document') {
          final result = await _summarizeToDocument(project, tc, args);
          results.add(result);
        } else if (tc.name == 'ask_question') {
          final text = args['text'] as String;
          final optionsList = (args['options'] as List?)
              ?.map(
                (o) => QuestionOption(
                  id: o['id'] as String,
                  label: o['label'] as String,
                ),
              )
              .toList();
          results.add(ToolExecutionResult(
            toolCallId: tc.id,
            toolName: tc.name,
            result: '已向用户提问：$text',
            success: true,
            options: optionsList,
          ));
        } else {
          final result = await _executeSingle(project, tc.name, args);
          results.add(ToolExecutionResult(
            toolCallId: tc.id,
            toolName: tc.name,
            result: result,
            success: true,
          ));
        }
      } catch (e) {
        results.add(ToolExecutionResult(
          toolCallId: tc.id,
          toolName: tc.name,
          result: '执行失败: $e',
          success: false,
        ));
      }
    }
    return results;
  }

  @override
  String buildReport(List<ToolExecutionResult> results) {
    if (results.isEmpty) return '';
    return results
        .asMap()
        .entries
        .map((e) => e.value.toReportLine(e.key + 1))
        .join('\n');
  }

  Future<String> _executeSingle(
    Project project,
    String name,
    Map<String, dynamic> args,
  ) async {
    switch (name) {
      case 'read_document':
        return _readDocument(project, args['filename'] as String);
      case 'web_search':
        final query = args['query'] as String? ?? '';
        if (query.isEmpty) return '搜索关键词为空';
        return _searchService.searchAsText(query);
      case 'create_document':
        return _createDocumentSimple(project, args);
      case 'list_documents':
        return _listDocuments(project);
      case 'summarize_to_document':
        return _summarizeToDocumentSimple(project, args);
      case 'search_memory':
        return _searchMemory(project, args['query'] as String);
      case 'add_to_favorites':
        return _addToFavorites(project, args);
      case 'ask_question':
        final text = args['text'] as String;
        return '已向用户提问：$text';
      default:
        return '未知工具: $name';
    }
  }

  Future<String> _readDocument(Project project, String filename) async {
    final metas = await _documentService.listDocumentMetas(project.id);
    final match = metas.where(
      (m) =>
          (m.displayName != null && m.displayName == filename) ||
          m.filename == filename ||
          m.id == filename,
    );
    if (match.isEmpty) return '未找到文档: $filename';
    try {
      return await _documentService.readDocument(project.id, match.first.id);
    } catch (e) {
      return '读取文档失败: $e';
    }
  }

  Future<String> _createDocumentSimple(
    Project project,
    Map<String, dynamic> args,
  ) async {
    final filename = args['filename'] as String;
    final content = args['content'] as String;
    final docId =
        await _documentService.createDocument(project.id, filename, content);
    await _projectRepository.addDocument(project.id, docId);
    return '文档 $filename 已创建';
  }

  Future<ToolExecutionResult> _createDocument(
    Project project,
    CompletedToolCall toolCall,
    Map<String, dynamic> args,
  ) async {
    final filename = args['filename'] as String;
    final content = args['content'] as String;
    final docId =
        await _documentService.createDocument(project.id, filename, content);
    await _projectRepository.addDocument(project.id, docId);

    final documentChange = DocumentChange(
      documentId: docId,
      displayName: filename,
      added: content.split('\n').length,
      removed: 0,
      diffSummary: '新建文档',
    );

    return ToolExecutionResult(
      toolCallId: toolCall.id,
      toolName: toolCall.name,
      result: '文档 $filename 已创建',
      success: true,
      documentChange: documentChange,
    );
  }

  Future<ToolExecutionResult> _updateDocument(
    Project project,
    CompletedToolCall toolCall,
    Map<String, dynamic> args,
  ) async {
    final filename = args['filename'] as String;
    final content = args['content'] as String;

    final metas = await _documentService.listDocumentMetas(project.id);
    final match = metas.where(
      (m) =>
          (m.displayName != null && m.displayName == filename) ||
          m.filename == filename ||
          m.id == filename,
    );
    if (match.isEmpty) {
      return ToolExecutionResult(
        toolCallId: toolCall.id,
        toolName: toolCall.name,
        result: '未找到文档: $filename',
        success: false,
      );
    }

    final docId = match.first.id;
    final displayName = match.first.displayName ?? docId;
    final diffResult =
        await _documentService.updateDocument(project.id, docId, content);

    final documentChange = DocumentChange(
      documentId: docId,
      displayName: displayName,
      added: diffResult.added,
      removed: diffResult.removed,
      diffSummary: diffResult.summary,
    );

    return ToolExecutionResult(
      toolCallId: toolCall.id,
      toolName: toolCall.name,
      result: '文档 $filename 已更新。${diffResult.summary}',
      success: true,
      documentChange: documentChange,
    );
  }

  Future<String> _listDocuments(Project project) async {
    final metas = await _documentService.listDocumentMetas(project.id);
    if (metas.isEmpty) return '当前项目没有文档';
    return '当前项目文档列表：\n${metas.map((m) => '- ${m.displayName ?? m.id}').join('\n')}';
  }

  Future<String> _summarizeToDocumentSimple(
    Project project,
    Map<String, dynamic> args,
  ) async {
    final filename = args['filename'] as String;
    final content = args['content'] as String;
    final docId =
        await _documentService.createDocument(project.id, filename, content);
    await _projectRepository.addDocument(project.id, docId);
    return '已整理为文档：$filename';
  }

  Future<ToolExecutionResult> _summarizeToDocument(
    Project project,
    CompletedToolCall toolCall,
    Map<String, dynamic> args,
  ) async {
    final filename = args['filename'] as String;
    final content = args['content'] as String;
    final docId =
        await _documentService.createDocument(project.id, filename, content);
    await _projectRepository.addDocument(project.id, docId);

    final documentChange = DocumentChange(
      documentId: docId,
      displayName: filename,
      added: content.split('\n').length,
      removed: 0,
      diffSummary: '整理为文档',
    );

    return ToolExecutionResult(
      toolCallId: toolCall.id,
      toolName: toolCall.name,
      result: '已整理为文档：$filename',
      success: true,
      documentChange: documentChange,
    );
  }

  Future<String> _searchMemory(Project project, String query) async {
    if (query.isEmpty) return '搜索关键词为空';
    final results = await _memoryService.search(project.id, query);
    if (results.isEmpty) {
      final globalResults = await _memoryService.searchGlobal(query);
      if (globalResults.isEmpty) return '未找到相关记忆';
      return '跨项目记忆：\n${globalResults.map((m) => '- [${m.type}] ${m.content}').join('\n')}';
    }
    return '相关记忆：\n${results.map((m) => '- [${m.type}] ${m.content}').join('\n')}';
  }

  Future<String> _addToFavorites(
    Project project,
    Map<String, dynamic> args,
  ) async {
    final content = args['content'] as String;
    final keywords = args['keywords'] as String?;
    await _memoryService.addFavorite(
      projectId: project.id,
      content: content,
      keywords: keywords,
    );
    return '已收藏：$content';
  }
}
