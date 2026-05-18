import '../../database/daos/chat_dao.dart';
import '../../database/daos/message_dao.dart';
import '../../domain/models/chat.dart';
import '../../domain/models/message.dart';
import '../../domain/models/project.dart';
import '../../services/asr_service.dart';
import '../../services/llm_service.dart';

class ChatRepository {
  String _apiKey = '';
  LlmService? _llmService;
  final AsrService _asrService;
  final ChatDao _chatDao;
  final MessageDao _messageDao;

  ChatRepository({
    String apiKey = '',
    AsrService? asrService,
    required ChatDao chatDao,
    required MessageDao messageDao,
  })  : _apiKey = apiKey,
        _asrService = asrService ?? AsrService(),
        _chatDao = chatDao,
        _messageDao = messageDao {
    if (apiKey.isNotEmpty) {
      _llmService = LlmService(apiKey: apiKey);
    }
  }

  void setApiKey(String apiKey) {
    if (_apiKey == apiKey) return;
    _apiKey = apiKey;
    _llmService = apiKey.isNotEmpty ? LlmService(apiKey: apiKey) : null;
  }

  void updateAsrCredentials({
    required String appId,
    required String apiKey,
    required String apiSecret,
  }) {
    _asrService.updateCredentials(
      appId: appId,
      apiKey: apiKey,
      apiSecret: apiSecret,
    );
  }

  List<Map<String, String>> buildContext({
    required Project project,
    required List<ChatMessage> history,
    required String currentUserMessage,
  }) {
    return buildContextMessages(
      systemPrompt: project.systemPrompt,
      history: history,
      currentUserMessage: currentUserMessage,
    );
  }

  Stream<String> chatStream({
    required Project project,
    required List<ChatMessage> history,
    required String userMessage,
  }) {
    if (_llmService == null) {
      throw Exception('API Key 未设置，请在设置中配置');
    }
    final context = buildContext(
      project: project,
      history: history,
      currentUserMessage: userMessage,
    );
    return _llmService!.chatStream(
      messages: context,
      model: project.model,
      temperature: project.temperature,
    );
  }

  Future<ChatMessage> saveUserMessage({
    required String chatId,
    required String content,
    String? audioPath,
  }) async {
    final message = ChatMessage(
      chatId: chatId,
      role: MessageRole.user,
      content: content,
      audioPath: audioPath,
    );
    return await _messageDao.insert(message);
  }

  Future<ChatMessage> saveAssistantMessage({
    required String chatId,
    required String content,
  }) async {
    final message = ChatMessage(
      chatId: chatId,
      role: MessageRole.assistant,
      content: content,
    );
    return await _messageDao.insert(message);
  }

  Future<List<ChatMessage>> getHistory(String chatId, {int limit = 50}) {
    return _messageDao.getByChatId(chatId, limit: limit);
  }

  Future<Chat> createChat({String? projectId}) {
    return _chatDao.create(projectId: projectId, title: '新对话');
  }

  Future<void> updateChatTitle(String chatId, String title) {
    return _chatDao.updateTitle(chatId, title);
  }

  Future<Chat?> getChat(String chatId) {
    return _chatDao.getById(chatId);
  }

  Future<List<Chat>> getChats(String? projectId) {
    if (projectId != null) {
      return _chatDao.getByProjectId(projectId);
    }
    return _chatDao.getAll();
  }

  Future<void> deleteChat(String chatId) async {
    await _messageDao.deleteByChatId(chatId);
    await _chatDao.delete(chatId);
  }

  Future<String> generateTitle(String firstMessage) async {
    if (_llmService == null) {
      throw Exception('API Key 未设置，请在设置中配置');
    }
    final title = await _llmService!.chatSync(
      messages: [
        {
          'role': 'user',
          'content':
              '根据以下用户的第一条消息，为这次对话生成一个简短的标题（不超过20个字），直接返回标题内容，不要任何额外说明。\n\n用户消息：$firstMessage',
        },
      ],
      temperature: 0.3,
    );
    return title.trim();
  }

  Future<String> transcribeAudio(String audioFilePath) async {
    return _asrService.recognize(audioFilePath);
  }
}