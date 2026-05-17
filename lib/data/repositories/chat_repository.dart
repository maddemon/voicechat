import '../../domain/models/message.dart';
import '../../domain/models/project.dart';
import '../../services/asr_service.dart';
import '../../services/llm_service.dart';
import '../../database/daos/message_dao.dart';

class ChatRepository {
  final LlmService _llmService;
  final AsrService _asrService;
  final MessageDao _messageDao;

  ChatRepository({
    required LlmService llmService,
    AsrService? asrService,
    required MessageDao messageDao,
  })  : _llmService = llmService,
        _asrService = asrService ?? AsrService(),
        _messageDao = messageDao;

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
    final context = buildContext(
      project: project,
      history: history,
      currentUserMessage: userMessage,
    );
    return _llmService.chatStream(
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