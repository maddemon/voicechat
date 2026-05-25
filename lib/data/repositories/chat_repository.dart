import 'package:openai_dart/openai_dart.dart' as oai;

import '../../database/daos/chat_dao.dart';
import '../../database/daos/message_dao.dart';
import '../../database/daos/provider_config_dao.dart';
import '../../domain/models/chat.dart';
import '../../domain/models/media_attachment.dart';
import '../../domain/models/message.dart';
import '../../domain/models/project.dart';
import '../../domain/models/question_option.dart';
import '../../domain/models/thinking_step.dart';
import '../../domain/models/settings.dart';
import '../../services/asr_service.dart';
import '../../services/document_service.dart';
import '../../services/llm_client.dart';
import '../../services/memory_service.dart';
import '../../services/search_service.dart';
import '../../services/tool_executor.dart';
import 'chat_repository/chat_crud.dart';
import 'chat_repository/chat_stream.dart';
import 'chat_repository/chat_summary.dart';
import 'chat_repository/conversation_context_builder.dart';

class ChatRepository {
  final AsrService _asrService;
  LlmClient? _llmClient;
  late final ChatCrudMixin _crudMixin;
  late final ChatStreamMixin _streamMixin;
  late final ChatSummaryMixin _summaryMixin;
  final MessageDao _messageDao;
  final ProviderConfigDao _providerConfigDao;

  ChatRepository({
    String apiKey = '',
    AsrService? asrService,
    required ChatDao chatDao,
    required MessageDao messageDao,
    required ToolExecutor toolExecutor,
    required SearchService searchService,
    required DocumentService documentService,
    required MemoryService memoryService,
    required ProviderConfigDao providerConfigDao,
  })  : _asrService = asrService ?? AsrService(),
        _messageDao = messageDao,
        _providerConfigDao = providerConfigDao {
    if (apiKey.isNotEmpty) {
      _llmClient = LlmClient(apiKey: apiKey);
    }
    _crudMixin = ChatCrudMixin(chatDao: chatDao, messageDao: messageDao);
    _streamMixin = ChatStreamMixin(
      llmClient: _llmClient,
      searchService: searchService,
      toolExecutor: toolExecutor,
      contextBuilder: ConversationContextBuilder(
        documentService: documentService,
        memoryService: memoryService,
        chatDao: chatDao,
      ),
    );
    _summaryMixin = ChatSummaryMixin(
      llmClient: _llmClient,
      chatDao: chatDao,
      messageDao: messageDao,
    );
  }

  void setApiKey(String apiKey, {String? baseUrl}) {
    _llmClient?.close();
    _llmClient =
        apiKey.isNotEmpty ? LlmClient(apiKey: apiKey, baseUrl: baseUrl) : null;
    _streamMixin.setLlmClient(_llmClient);
    _summaryMixin.setLlmClient(_llmClient);
  }

  Future<void> configureForModel(String modelId) async {
    final config = await _providerConfigDao.getByModelId(modelId);
    if (config != null) {
      setApiKey(config.apiKey, baseUrl: config.baseUrl);
    }
  }

  bool get isLlmAvailable => _llmClient != null;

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

  Future<List<oai.ChatMessage>> buildContext({
    required Project project,
    required List<ChatMessage> history,
    required String currentUserMessage,
    String? chatSummary,
    String? projectSummary,
    String? focusDocument,
    String? documentIndex,
    String? memoryContext,
    String? otherChatSummaries,
  }) {
    return _streamMixin.buildContext(
      project: project,
      history: history,
      currentUserMessage: currentUserMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
      focusDocument: focusDocument,
      documentIndex: documentIndex,
      memoryContext: memoryContext,
      otherChatSummaries: otherChatSummaries,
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
    List<MediaAttachment> media = const [],
  }) async {
    return await _crudMixin.saveUserMessage(
      chatId: chatId,
      content: content,
      audioPath: audioPath,
      media: media,
    );
  }

  Future<ChatMessage> saveAssistantMessage({
    required String chatId,
    required String content,
    List<DocumentChange> documentChanges = const [],
    List<QuestionOption> questionOptions = const [],
    List<ThinkingStep> thinkingSteps = const [],
    bool isIncomplete = false,
  }) async {
    return await _crudMixin.saveAssistantMessage(
      chatId: chatId,
      content: content,
      documentChanges: documentChanges,
      questionOptions: questionOptions,
      thinkingSteps: thinkingSteps,
      isIncomplete: isIncomplete,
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

  Future<void> touchUpdatedAt(String chatId) {
    return _crudMixin.touchUpdatedAt(chatId);
  }

  Future<Chat?> getChat(String chatId) {
    return _crudMixin.getChat(chatId);
  }

  Future<List<Chat>> getChats(String? projectId) {
    return _crudMixin.getChats(projectId);
  }

  Future<List<Chat>> searchChats(String projectId, String query) {
    return _crudMixin.searchChats(projectId, query);
  }

  Future<List<MessageSearchResult>> searchMessagesByContent({
    required String projectId,
    required String keyword,
  }) {
    return _messageDao.searchMessagesByKeyword(
      projectId: projectId,
      keyword: keyword,
    );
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

  Future<void> updateMessageTokenUsage({
    required String messageId,
    required int completionTokens,
    required int promptTokens,
    int? cachedTokens,
    int totalPromptTokens = 0,
  }) async {
    await _messageDao.updateTokenUsage(
      messageId: messageId,
      completionTokens: completionTokens,
      promptTokens: promptTokens,
      cachedTokens: cachedTokens,
      totalPromptTokens: totalPromptTokens,
    );
  }

  Future<String> generateProjectSummary(String projectId) async {
    return await _summaryMixin.generateProjectSummary(projectId);
  }

  Future<String> callLlmSync({
    required List<oai.ChatMessage> messages,
    required String model,
    double temperature = 0.3,
  }) async {
    if (_llmClient == null) {
      throw Exception('API Key 未设置');
    }
    return await _llmClient!.chatSync(
      messages: messages,
      model: model,
      temperature: temperature,
    );
  }

  // ─── Tool-Enabled Streaming ──────────────────────────────────────

  Stream<ChatStreamEvent> chatStreamWithTools({
    required Project project,
    required List<ChatMessage> history,
    required String userMessage,
    String? chatSummary,
    String? projectSummary,
    bool deepThinkingEnabled = false,
    String? defaultModel,
    String? focusDocument,
    bool contextInjectionEnabled = true,
    String? currentChatId,
    List<MediaAttachment> currentUserMedia = const [],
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
      contextInjectionEnabled: contextInjectionEnabled,
      currentChatId: currentChatId,
      currentUserMedia: currentUserMedia,
    );
  }
}
