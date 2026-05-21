import 'package:openai_dart/openai_dart.dart' as oai;

import '../../../config/app_config.dart';
import '../../../database/daos/chat_dao.dart';
import '../../../database/daos/message_dao.dart';
import '../../../domain/models/message.dart';
import '../../../services/llm_client.dart';

class ChatSummaryMixin {
  LlmClient? _llmClient;
  final ChatDao _chatDao;
  final MessageDao _messageDao;

  ChatSummaryMixin({
    required LlmClient? llmClient,
    required ChatDao chatDao,
    required MessageDao messageDao,
  })  : _llmClient = llmClient,
        _chatDao = chatDao,
        _messageDao = messageDao;

  void setLlmClient(LlmClient? client) {
    _llmClient = client;
  }

  Future<String> generateTitle(String firstMessage) async {
    if (_llmClient == null) {
      throw Exception('API Key 未设置，请在设置中配置');
    }
    final title = await _llmClient!.chatSync(
      messages: [
        oai.ChatMessage.user(
          '根据以下用户的第一条消息，为这次对话生成一个简短的标题（不超过20个字），直接返回标题内容，不要任何额外说明。\n\n用户消息：$firstMessage',
        ),
      ],
      model: AppConfig.defaultModel,
      temperature: AppConfig.titleGenerationTemperature,
    );
    return title.trim();
  }

  Future<String> getChatSummary(String chatId) async {
    final chat = await _chatDao.getById(chatId);
    return chat?.summary ?? '';
  }

  Future<void> updateChatSummary(String chatId) async {
    if (_llmClient == null) return;
    final messages = await _messageDao.getByChatId(chatId);
    if (messages.isEmpty) return;

    final oldSummary = await getChatSummary(chatId);
    final newMessages = messages
        .map((m) => '${m.role == MessageRole.user ? '用户' : 'AI'}：${m.content}')
        .join('\n\n');

    final prompt = oldSummary.isNotEmpty
        ? '以下是已有的对话摘要：\n$oldSummary\n\n'
            '以下是新的对话内容：\n$newMessages\n\n'
            '请结合已有摘要和新的内容，生成一份更新的对话摘要（不超过300字），'
            '保留关键信息和结论。'
        : '请总结以下对话的关键内容和结论（不超过300字）：\n\n$newMessages';

    final summary = await _llmClient!.chatSync(
      messages: [
        oai.ChatMessage.system('你是一个对话摘要助手，擅长提炼关键信息。'),
        oai.ChatMessage.user(prompt),
      ],
      model: AppConfig.defaultModel,
      temperature: AppConfig.summaryGenerationTemperature,
    );
    await _chatDao.updateSummary(chatId, summary.trim());
  }

  Future<String> generateProjectSummary(String projectId) async {
    if (_llmClient == null) return '';
    final chats = await _chatDao.getByProjectId(projectId);
    final summaries = chats
        .map((c) => '【${c.title}】${c.summary}')
        .where((s) => s.isNotEmpty)
        .join('\n\n');
    if (summaries.isEmpty) return '';

    final merged = await _llmClient!.chatSync(
      messages: [
        oai.ChatMessage.system(
          '你是一个项目进展摘要助手。'
          '请将以下各个对话的摘要整合为一个连贯的项目进展总结（不超过300字），'
          '按时间顺序梳理关键进展。',
        ),
        oai.ChatMessage.user(summaries),
      ],
      model: AppConfig.defaultModel,
      temperature: AppConfig.summaryGenerationTemperature,
    );
    return merged.trim();
  }
}
