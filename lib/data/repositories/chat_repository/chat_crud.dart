import '../../../database/daos/chat_dao.dart';
import '../../../database/daos/message_dao.dart';
import '../../../domain/models/chat.dart';
import '../../../domain/models/message.dart';
import '../../../domain/models/media_attachment.dart';
import '../../../domain/models/question_option.dart';
import '../../../domain/models/thinking_step.dart';

/// ChatRepository 的 CRUD 和消息操作模块
class ChatCrudMixin {
  final ChatDao _chatDao;
  final MessageDao _messageDao;

  ChatCrudMixin({
    required ChatDao chatDao,
    required MessageDao messageDao,
  })  : _chatDao = chatDao,
        _messageDao = messageDao;

  Future<List<Chat>> getRecentChats(int limit) async {
    return _chatDao.getRecent(limit);
  }

  Future<ChatMessage> saveUserMessage({
    required String chatId,
    required String content,
    String? audioPath,
    List<MediaAttachment> media = const [],
  }) async {
    final message = ChatMessage(
      chatId: chatId,
      role: MessageRole.user,
      content: content,
      audioPath: audioPath,
      media: media,
    );
    return await _messageDao.insert(message);
  }

  Future<ChatMessage> saveAssistantMessage({
    required String chatId,
    required String content,
    List<DocumentChange> documentChanges = const [],
    List<QuestionOption> questionOptions = const [],
    List<ThinkingStep> thinkingSteps = const [],
    bool isIncomplete = false,
  }) async {
    final message = ChatMessage(
      chatId: chatId,
      role: MessageRole.assistant,
      content: content,
      documentChanges: documentChanges,
      questionOptions: questionOptions,
      thinkingSteps: thinkingSteps,
      isIncomplete: isIncomplete,
    );
    return await _messageDao.insert(message);
  }

  Future<List<ChatMessage>> getHistory(String chatId, {int limit = 50}) {
    return _messageDao.getByChatId(chatId, limit: limit);
  }

  Future<Chat> createChat({String? projectId}) {
    return _chatDao.create(projectId: projectId, title: '新对话');
  }

  Future<void> touchUpdatedAt(String chatId) {
    return _chatDao.touchUpdatedAt(chatId);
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

  Future<List<Chat>> searchChats(String projectId, String query) {
    return _chatDao.searchByProjectId(projectId, query);
  }

  Future<void> deleteChat(String chatId) async {
    await _messageDao.deleteByChatId(chatId);
    await _chatDao.delete(chatId);
  }

  Future<void> updateMessageContent({
    required String chatId,
    required String messageId,
    required String newContent,
  }) async {
    await _messageDao.updateContent(messageId, newContent);
  }
}
