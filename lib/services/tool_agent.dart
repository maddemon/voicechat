import 'dart:io';

import '../data/models/tool_call.dart';
import '../data/repositories/project_repository.dart';
import '../domain/models/project.dart';
import '../services/diff_service.dart';
import '../services/document_service.dart';
import '../services/search_service.dart';

class ToolExecutionResult {
  final String toolName;
  final String result;
  final bool success;

  const ToolExecutionResult({
    required this.toolName,
    required this.result,
    required this.success,
  });

  String toReportLine(int index) => '[$index] $toolName: $result';
}

class ToolAgent {
  final SearchService _searchService;
  final DocumentService _documentService;
  final ProjectRepository _projectRepository;

  ToolAgent({
    required SearchService searchService,
    required DocumentService documentService,
    required ProjectRepository projectRepository,
  })  : _searchService = searchService,
        _documentService = documentService,
        _projectRepository = projectRepository;

  static List<Map<String, dynamic>> getEnabledTools(
    Project project, {
    required bool searchEnabled,
  }) {
    final tools = <Map<String, dynamic>>[];
    if (project.documents.isNotEmpty) {
      tools.addAll(documentReadTools);
    }
    if (project.id != 'default') {
      tools.addAll(documentWriteTools);
      if (project.documents.isEmpty) {
        tools.addAll(documentReadTools);
      }
    }
    if (searchEnabled) {
      tools.addAll(webSearchTool);
    }
    return tools;
  }

  Future<List<ToolExecutionResult>> executeToolCalls(
    Project project,
    List<ToolCall> toolCalls,
  ) async {
    final results = <ToolExecutionResult>[];
    for (final tc in toolCalls) {
      try {
        final result = await _executeSingle(project, tc);
        results.add(ToolExecutionResult(
          toolName: tc.name,
          result: result,
          success: true,
        ));
      } catch (e) {
        results.add(ToolExecutionResult(
          toolName: tc.name,
          result: '执行失败: $e',
          success: false,
        ));
      }
    }
    return results;
  }

  String buildToolReport(List<ToolExecutionResult> results) {
    if (results.isEmpty) return '';
    return results
        .asMap()
        .entries
        .map((e) => e.value.toReportLine(e.key + 1))
        .join('\n');
  }

  Future<String> _executeSingle(Project project, ToolCall tc) async {
    switch (tc.name) {
      case 'read_document':
        return _readDocument(project, tc.arguments['filename'] as String);
      case 'web_search':
        final query = tc.arguments['query'] as String? ?? '';
        if (query.isEmpty) return '搜索关键词为空';
        return _searchService.searchAsText(query);
      case 'create_document':
        return _createDocument(project, tc);
      case 'update_document':
        return _updateDocument(project, tc);
      case 'list_documents':
        return _listDocuments(project);
      case 'summarize_to_document':
        return _summarizeToDocument(project, tc);
      default:
        return '未知工具: ${tc.name}';
    }
  }

  Future<String> _readDocument(Project project, String filename) async {
    final match = project.documents.where(
      (path) => path.endsWith(filename) || path.contains('/$filename'),
    );
    if (match.isEmpty) return '未找到文档: $filename';
    final file = File(match.first);
    if (!await file.exists()) return '文档文件不存在: $filename';
    return await file.readAsString();
  }

  Future<String> _createDocument(Project project, ToolCall tc) async {
    final filename = tc.arguments['filename'] as String;
    final content = tc.arguments['content'] as String;
    final docPath =
        await _documentService.createDocument(project.id, filename, content);
    await _projectRepository.addDocument(project.id, docPath);
    return '文档 $filename 已创建';
  }

  Future<String> _updateDocument(Project project, ToolCall tc) async {
    final filename = tc.arguments['filename'] as String;
    final content = tc.arguments['content'] as String;
    final result =
        await _documentService.updateDocument(project.id, filename, content);
    return '文档 $filename 已更新。${result.summary}';
  }

  Future<String> _listDocuments(Project project) async {
    final docs = await _documentService.listDocuments(project.id);
    if (docs.isEmpty) return '当前项目没有文档';
    return '当前项目文档列表：\n${docs.map((d) => '- $d').join('\n')}';
  }

  Future<String> _summarizeToDocument(Project project, ToolCall tc) async {
    final filename = tc.arguments['filename'] as String;
    final content = tc.arguments['content'] as String;
    final docPath =
        await _documentService.createDocument(project.id, filename, content);
    await _projectRepository.addDocument(project.id, docPath);
    return '已整理为文档：$filename';
  }

  static final List<Map<String, dynamic>> documentReadTools = [
    {
      'type': 'function',
      'function': {
        'name': 'read_document',
        'description': '阅读参考文档的完整内容。当用户询问文档的细节、或需要查阅某份参考文档的全文才能准确回答时，调用此函数。',
        'parameters': {
          'type': 'object',
          'properties': {
            'filename': {
              'type': 'string',
              'description': '参考文档的文件名，如"人物设定.md"、"第一章大纲.md"等',
            },
          },
          'required': ['filename'],
        },
      },
    },
  ];

  static final List<Map<String, dynamic>> documentWriteTools = [
    {
      'type': 'function',
      'function': {
        'name': 'create_document',
        'description': '创建新文档。当用户要求新建文档、起草文章、编写章节时调用此函数。',
        'parameters': {
          'type': 'object',
          'properties': {
            'filename': {
              'type': 'string',
              'description': '文档文件名，如"第一章.md"',
            },
            'content': {
              'type': 'string',
              'description': '文档完整内容',
            },
          },
          'required': ['filename', 'content'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'update_document',
        'description': '修改已有文档的内容。修改前会自动保存版本快照，用户可以查看差异和撤回。',
        'parameters': {
          'type': 'object',
          'properties': {
            'filename': {
              'type': 'string',
              'description': '要修改的文档文件名',
            },
            'content': {
              'type': 'string',
              'description': '修改后的完整文档内容',
            },
          },
          'required': ['filename', 'content'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'list_documents',
        'description': '列出当前项目所有文档。当用户想查看有哪些文档时调用。',
        'parameters': {
          'type': 'object',
          'properties': {},
          'required': [],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'summarize_to_document',
        'description': '将当前对话整理为文档保存。当用户说"整理一下"、"总结成文档"时调用。',
        'parameters': {
          'type': 'object',
          'properties': {
            'filename': {
              'type': 'string',
              'description': '文档文件名',
            },
            'content': {
              'type': 'string',
              'description': '整理后的文档内容，结构清晰，去除口语化',
            },
          },
          'required': ['filename', 'content'],
        },
      },
    },
  ];

  static final List<Map<String, dynamic>> webSearchTool = [
    {
      'type': 'function',
      'function': {
        'name': 'web_search',
        'description': '联网搜索互联网。当用户询问实时信息、最新资讯或你不确定的知识时，调用此函数获取最新搜索结果。',
        'parameters': {
          'type': 'object',
          'properties': {
            'query': {
              'type': 'string',
              'description': '搜索关键词，尽量简洁准确',
            },
          },
          'required': ['query'],
        },
      },
    },
  ];
}
