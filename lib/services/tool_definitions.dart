import 'package:openai_dart/openai_dart.dart' as oai;

import '../config/scene_templates.dart';
import '../domain/models/project.dart';

class ToolDefinitions {
  ToolDefinitions._();

  static List<oai.Tool> getEnabledTools(
    Project project, {
    required bool searchEnabled,
  }) {
    final preset = sceneTemplates[project.sceneType];
    final tools = <oai.Tool>[];

    if (preset != null) {
      for (final toolName in preset.enabledTools) {
        switch (toolName) {
          case 'read_document':
            tools.add(readDocumentTool);
          case 'create_document':
            tools.add(createDocumentTool);
          case 'update_document':
            tools.add(updateDocumentTool);
          case 'list_documents':
            tools.add(listDocumentsTool);
          case 'summarize_to_document':
            tools.add(summarizeToDocumentTool);
          case 'web_search':
            if (searchEnabled) tools.add(webSearchTool);
          case 'search_memory':
            tools.add(searchMemoryTool);
          case 'add_to_favorites':
            tools.add(addToFavoritesTool);
          case 'add_to_memory':
            tools.add(addToMemoryTool);
          case 'ask_question':
            tools.add(askQuestionTool);
        }
      }
    } else {
      if (searchEnabled) {
        tools.add(webSearchTool);
      }
      tools.addAll([
        createDocumentTool,
        summarizeToDocumentTool,
        listDocumentsTool,
        searchMemoryTool,
      ]);
      if (project.documents.isNotEmpty) {
        tools.addAll([readDocumentTool, updateDocumentTool]);
      }
    }

    return tools;
  }

  static oai.Tool get readDocumentTool => oai.Tool.function(
        name: 'read_document',
        description: '阅读参考文档的完整内容。当用户询问文档的细节、或需要查阅某份参考文档的全文才能准确回答时，调用此函数。',
        parameters: {
          'type': 'object',
          'properties': {
            'filename': {
              'type': 'string',
              'description': '参考文档的文件名，如"人物设定.md"、"第一章大纲.md"等',
            },
          },
          'required': ['filename'],
        },
      );

  static oai.Tool get createDocumentTool => oai.Tool.function(
        name: 'create_document',
        description: '创建新文档。当用户要求新建文档、起草文章、编写章节时调用此函数。',
        parameters: {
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
      );

  static oai.Tool get updateDocumentTool => oai.Tool.function(
        name: 'update_document',
        description: '修改已有文档的内容。修改前会自动保存版本快照，用户可以查看差异和撤回。',
        parameters: {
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
      );

  static oai.Tool get listDocumentsTool => oai.Tool.function(
        name: 'list_documents',
        description: '列出当前项目所有文档。当用户想查看有哪些文档时调用。',
        parameters: {
          'type': 'object',
          'properties': <String, Object>{},
          'required': <String>[],
        },
      );

  static oai.Tool get summarizeToDocumentTool => oai.Tool.function(
        name: 'summarize_to_document',
        description: '将当前对话整理为文档保存。当用户说"整理一下"、"总结成文档"时调用。',
        parameters: {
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
      );

  static oai.Tool get webSearchTool => oai.Tool.function(
        name: 'web_search',
        description: '联网搜索互联网。当用户询问实时信息、最新资讯或你不确定的知识时，调用此函数获取最新搜索结果。',
        parameters: {
          'type': 'object',
          'properties': {
            'query': {
              'type': 'string',
              'description': '搜索关键词，尽量简洁准确',
            },
          },
          'required': ['query'],
        },
      );

  static oai.Tool get searchMemoryTool => oai.Tool.function(
        name: 'search_memory',
        description: '搜索长期记忆。当需要回忆之前对话中的重要信息、用户偏好或关键结论时调用此函数。',
        parameters: {
          'type': 'object',
          'properties': {
            'query': {
              'type': 'string',
              'description': '搜索关键词',
            },
          },
          'required': ['query'],
        },
      );

  static oai.Tool get askQuestionTool => oai.Tool.function(
        name: 'ask_question',
        description: '向用户提出引导性问题，问题会展示在对话中。用户自由回复，不阻断对话流。'
            '亮屏下选项渲染为可点选按钮，息屏下TTS播报选项供参考。',
        parameters: {
          'type': 'object',
          'properties': {
            'text': {
              'type': 'string',
              'description': '问题文本',
            },
            'options': {
              'type': 'array',
              'description': '可选的参考选项，亮屏下渲染为可点选按钮',
              'items': {
                'type': 'object',
                'properties': {
                  'id': {
                    'type': 'string',
                    'description': '选项标识',
                  },
                  'label': {
                    'type': 'string',
                    'description': '选项显示文本',
                  },
                },
                'required': ['id', 'label'],
              },
            },
          },
          'required': ['text'],
        },
      );

  static oai.Tool get addToFavoritesTool => oai.Tool.function(
        name: 'add_to_favorites',
        description: '将重要内容加入收藏夹。当用户说"收藏这个"、"保存这段回复"时调用。'
            '收藏是用户个人书签，不用于 AI 长期记忆。',
        parameters: {
          'type': 'object',
          'properties': {
            'content': {
              'type': 'string',
              'description': '要收藏的完整内容',
            },
            'keywords': {
              'type': 'string',
              'description': '关键词，逗号分隔',
            },
          },
          'required': ['content'],
        },
      );

  static oai.Tool get addToMemoryTool => oai.Tool.function(
        name: 'add_to_memory',
        description: '记录长期记忆。当用户说"记住这个"、"记住规则"、"我偏好xxx"、"我的习惯是xxx"时，'
            '将用户明确要求记住的信息写入长期记忆。记忆内容会被 AI 在后续对话中通过 search_memory 检索使用。',
        parameters: {
          'type': 'object',
          'properties': {
            'content': {
              'type': 'string',
              'description': '要记住的内容，如"用户偏好简洁的回答风格"',
            },
            'keywords': {
              'type': 'string',
              'description': '关键词，逗号分隔，便于后续检索',
            },
          },
          'required': ['content'],
        },
      );

  static const Map<String, String> displayNames = {
    'web_search': '搜索',
    'read_document': '读取',
    'create_document': '创建',
    'update_document': '修改',
    'list_documents': '列出文档',
    'summarize_to_document': '整理',
    'search_memory': '搜索记忆',
    'add_to_favorites': '收藏',
    'add_to_memory': '记住',
    'ask_question': '提问',
  };

  static const Map<String, String> displayIcons = {
    'web_search': '🔍',
    'read_document': '📄',
    'create_document': '✍️',
    'update_document': '✍️',
    'list_documents': '📋',
    'summarize_to_document': '📝',
    'search_memory': '🧠',
    'add_to_favorites': '⭐',
    'add_to_memory': '📝',
    'ask_question': '❓',
  };
}
