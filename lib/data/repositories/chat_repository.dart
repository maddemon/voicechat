import '../../database/daos/message_dao.dart';
import '../../domain/models/message.dart';
import '../../domain/models/project.dart';
import '../../services/asr_service.dart';
import '../../services/llm_service.dart';

class ChatRepository {
  String _apiKey = '';
  LlmService? _llmService;
  final AsrService _asrService;
  final MessageDao _messageDao;

  ChatRepository({
    String apiKey = '',
    AsrService? asrService,
    required MessageDao messageDao,
  })  : _apiKey = apiKey,
        _asrService = asrService ?? AsrService(),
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
    required String projectId,
    required String content,
    String? audioPath,
  }) async {
    final message = ChatMessage(
      projectId: projectId,
      role: MessageRole.user,
      content: content,
      audioPath: audioPath,
    );
    return await _messageDao.insert(message);
  }

  Future<ChatMessage> saveAssistantMessage({
    required String projectId,
    required String content,
  }) async {
    final message = ChatMessage(
      projectId: projectId,
      role: MessageRole.assistant,
      content: content,
    );
    return await _messageDao.insert(message);
  }

  Future<List<ChatMessage>> getHistory(String projectId, {int limit = 50}) {
    return _messageDao.getByProjectId(projectId, limit: limit);
  }

  Future<String> transcribeAudio(String audioFilePath) async {
    return _asrService.recognize(audioFilePath);
  }
}