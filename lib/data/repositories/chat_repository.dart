import '../../database/daos/chat_dao.dart';
import '../../database/daos/message_dao.dart';
import '../../domain/models/chat.dart';
import '../../domain/models/message.dart';
import '../../domain/models/project.dart';
import '../../domain/models/settings.dart';
import '../../services/asr_service.dart';
import '../../services/llm_service.dart';
import '../../services/search_service.dart';
import '../../services/tool_agent.dart';
import 'chat_repository/chat_crud.dart';
import 'chat_repository/chat_stream.dart';
import 'chat_repository/chat_summary.dart';

class ChatRepository {
  final AsrService _asrService;
  late final ChatCrudMixin _crudMixin;
  late final ChatStreamMixin _streamMixin;
  late final ChatSummaryMixin _summaryMixin;

  ChatRepository({
    String apiKey = '',
    AsrService? asrService,
    required ChatDao chatDao,
    required MessageDao messageDao,
    required ToolAgent toolAgent,
  }) : _asrService = asrService ?? AsrService() {
    final searchService = SearchService();

    _crudMixin = ChatCrudMixin(
      chatDao: chatDao,
      messageDao: messageDao,
    );

    _streamMixin = ChatStreamMixin(
      apiKey: apiKey,
      searchService: searchService,
      toolAgent: toolAgent,
    );

    _summaryMixin = ChatSummaryMixin(
      llmService: apiKey.isNotEmpty ? LlmService(apiKey: apiKey) : null,
      chatDao: chatDao,
      messageDao: messageDao,
    );
  }

  void setApiKey(String apiKey) {
    _streamMixin.setApiKey(apiKey);
    // Update LLM service in summary mixin as well
    if (apiKey.isNotEmpty) {
      _summaryMixin.setLlmService(LlmService(apiKey: apiKey));
    } else {
      _summaryMixin.setLlmService(null);
    }
  }

  void updateSearchConfig({
    required SearchEngine searchEngine,
    required String searchApiKey,
    String searchApiUser = '',
  }) {
    _streamMixin.updateSearchConfig(
      engine: searchEngine,
      apiKey: searchApiKey,
      apiUser: searchApiUser,
    );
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

  Future<List<Chat>> getRecentChats(int limit) async {
    return _crudMixin.getRecentChats(limit);
  }

  List<Map<String, String>> buildContext({
    required Project project,
    required List<ChatMessage> history,
    required String currentUserMessage,
    String? chatSummary,
    String? projectSummary,
    String? focusDocument,
  }) {
    return _streamMixin.buildContext(
      project: project,
      history: history,
      currentUserMessage: currentUserMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
      focusDocument: focusDocument,
    );
  }

  Stream<String> chatStream({
    required Project project,
    required List<ChatMessage> history,
    required String userMessage,
    String? chatSummary,
    String? projectSummary,
    bool deepThinkingEnabled = false,
    String? defaultModel,
  }) {
    return _streamMixin.chatStream(
      project: project,
      history: history,
      userMessage: userMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
      deepThinkingEnabled: deepThinkingEnabled,
      defaultModel: defaultModel,
    );
  }

  Future<ChatMessage> saveUserMessage({
    required String chatId,
    required String content,
    String? audioPath,
  }) async {
    return await _crudMixin.saveUserMessage(
      chatId: chatId,
      content: content,
      audioPath: audioPath,
    );
  }

  Future<ChatMessage> saveAssistantMessage({
    required String chatId,
    required String content,
  }) async {
    return await _crudMixin.saveAssistantMessage(
      chatId: chatId,
      content: content,
    );
  }

  Future<List<ChatMessage>> getHistory(String chatId, {int limit = 50}) {
    return _crudMixin.getHistory(chatId, limit: limit);
  }

  Future<Chat> createChat({String? projectId}) {
    return _crudMixin.createChat(projectId: projectId);
  }

  Future<void> updateChatTitle(String chatId, String title) {
    return _crudMixin.updateChatTitle(chatId, title);
  }

  Future<Chat?> getChat(String chatId) {
    return _crudMixin.getChat(chatId);
  }

  Future<List<Chat>> getChats(String? projectId) {
    return _crudMixin.getChats(projectId);
  }

  Future<void> deleteChat(String chatId) async {
    await _crudMixin.deleteChat(chatId);
  }

  Future<void> updateMessageContent({
    required String chatId,
    required String messageId,
    required String newContent,
  }) async {
    await _crudMixin.updateMessageContent(
      chatId: chatId,
      messageId: messageId,
      newContent: newContent,
    );
  }

  Future<String> generateTitle(String firstMessage) async {
    return await _summaryMixin.generateTitle(firstMessage);
  }

  Future<String> transcribeAudio(String audioFilePath) async {
    return _asrService.recognize(audioFilePath);
  }

  Future<String> getChatSummary(String chatId) async {
    return await _summaryMixin.getChatSummary(chatId);
  }

  Future<void> updateChatSummary(String chatId) async {
    await _summaryMixin.updateChatSummary(chatId);
  }

  Future<String> generateProjectSummary(String projectId) async {
    return await _summaryMixin.generateProjectSummary(projectId);
  }

  // ─── Tool-Enabled Streaming ──────────────────────────────────────

  Stream<String> chatStreamWithTools({
    required Project project,
    required List<ChatMessage> history,
    required String userMessage,
    String? chatSummary,
    String? projectSummary,
    bool deepThinkingEnabled = false,
    String? defaultModel,
    String? focusDocument,
  }) {
    return _streamMixin.chatStreamWithTools(
      project: project,
      history: history,
      userMessage: userMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
      deepThinkingEnabled: deepThinkingEnabled,
      defaultModel: defaultModel,
      focusDocument: focusDocument,
    );
  }
}
