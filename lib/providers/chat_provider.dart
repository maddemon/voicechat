import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/repositories/chat_repository.dart';
import '../database/daos/message_dao.dart';
import '../domain/models/chat.dart';
import '../domain/models/chat_streaming_state.dart';
import '../domain/models/message.dart';
import '../domain/models/settings.dart';
import '../services/favorite_service.dart';
import 'chat_provider/chat_messages_mixin.dart';
import 'chat_provider/chat_streaming_mixin.dart';
import 'tts_provider.dart';

enum ChatState { idle, loading, streaming, error }

class ChatProvider extends ChangeNotifier
    with ChatStreamingMixin, ChatMessagesMixin {
  final ChatRepository _repository;
  final FavoriteService _favoriteService;
  final TtsProvider? _ttsProvider;
  final _stateController = StreamController<ChatProvider>.broadcast();

  List<ChatMessage> _messages = [];
  ChatState _state = ChatState.idle;
  String _currentStreamingContent = '';
  String _currentStreamingReasoning = '';
  String _errorMessage = '';
  String _lastGeneratedTitle = '';
  Chat? _currentChat;
  List<Chat> _chats = [];
  String? _focusDocument;
  String? _pendingAudioMessageId;
  String? _pendingAudioPath;

  ChatProvider({
    required ChatRepository repository,
    required FavoriteService favoriteService,
    TtsProvider? ttsProvider,
  })  : _repository = repository,
        _favoriteService = favoriteService,
        _ttsProvider = ttsProvider;

  String? get focusDocument => _focusDocument;

  String? get pendingAudioPath => _pendingAudioPath;

  String? get pendingAudioMessageId => _pendingAudioMessageId;

  bool get isPendingAudio => _pendingAudioMessageId != null;

  void setPendingAudioState(String audioPath) {
    _pendingAudioPath = audioPath;
    if (_currentChat == null) return;
    final placeholder = ChatMessage(
      chatId: _currentChat!.id,
      role: MessageRole.user,
      content: '🎙️ 语音识别中…',
    );
    _pendingAudioMessageId = placeholder.id;
    _messages.add(placeholder);
    notify();
  }

  void updatePendingAudioContent(String content) {
    if (_pendingAudioMessageId == null) return;
    final index = _messages.indexWhere((m) => m.id == _pendingAudioMessageId);
    if (index < 0) return;
    _messages[index] = _messages[index].copyWith(content: content);
    notify();
  }

  void clearPendingAudioState() {
    if (_pendingAudioMessageId != null) {
      _messages.removeWhere((m) => m.id == _pendingAudioMessageId);
      _pendingAudioMessageId = null;
    }
    _pendingAudioPath = null;
    notify();
  }

  void setFocusDocument(String? filename) {
    _focusDocument = filename;
    notifyListeners();
  }

  @override
  ChatRepository get repository => _repository;

  // ─── 封装方法：替代 View 层直接访问 Repository ───
  Future<Chat?> getChat(String chatId) => _repository.getChat(chatId);
  Future<List<Chat>> getRecentChats(int limit) =>
      _repository.getRecentChats(limit);

  Future<void> addFavorite({
    required String projectId,
    required String content,
  }) async {
    final summary = FavoriteService.truncateSummary(content);
    await _favoriteService.addFavorite(
      projectId: projectId,
      summary: summary,
      content: content,
    );
  }

  Future<List<MessageSearchResult>> searchMessages({
    required String projectId,
    required String keyword,
  }) {
    return _repository.searchMessagesByContent(
      projectId: projectId,
      keyword: keyword,
    );
  }

  Future<void> updateChatTitle(String chatId, String title) async {
    await _repository.updateChatTitle(chatId, title);
    final index = _chats.indexWhere((c) => c.id == chatId);
    if (index >= 0) {
      _chats[index] = _chats[index].copyWith(
        title: title,
        updatedAt: DateTime.now(),
      );
    }
    if (_currentChat?.id == chatId) {
      _currentChat = _currentChat!.copyWith(
        title: title,
        updatedAt: DateTime.now(),
      );
    }
    notifyListeners();
  }

  Future<bool> isChatEmpty(String chatId) async {
    try {
      final messages = await _repository.getHistory(chatId);
      return messages.isEmpty;
    } catch (e) {
      return false;
    }
  }

  void updateApiKey(String apiKey, {String? baseUrl}) {
    _repository.setApiKey(apiKey, baseUrl: baseUrl);
  }

  void updateSearchConfig(AppSettings settings) {
    _repository.updateSearchConfig(
      searchEngine: settings.searchEngine,
      searchApiKey: settings.searchApiKey,
    );
  }

  @override
  List<ChatMessage> get messages => _messages;
  @override
  set messages(List<ChatMessage> value) {
    _messages = value;
  }

  @override
  ChatState get state => _state;
  @override
  set state(ChatState value) {
    _state = value;
  }

  @override
  String get currentStreamingContent => _currentStreamingContent;
  @override
  set currentStreamingContent(String value) {
    _currentStreamingContent = value;
  }

  @override
  String get currentStreamingReasoning => _currentStreamingReasoning;
  @override
  set currentStreamingReasoning(String value) {
    _currentStreamingReasoning = value;
  }

  @override
  String get errorMessage => _errorMessage;
  @override
  set errorMessage(String value) {
    _errorMessage = value;
  }

  @override
  String get lastGeneratedTitle => _lastGeneratedTitle;
  @override
  set lastGeneratedTitle(String value) {
    _lastGeneratedTitle = value;
  }

  @override
  Chat? get currentChat => _currentChat;
  @override
  set currentChat(Chat? value) {
    _currentChat = value;
  }

  @override
  List<Chat> get chats => _chats;
  @override
  set chats(List<Chat> value) {
    _chats = value;
  }

  @override
  TtsProvider? get ttsProvider => _ttsProvider;
  @override
  set ttsProvider(TtsProvider? value) {}

  Stream<ChatProvider> get stream => _stateController.stream;

  void notify() {
    notifyListeners();
    _stateController.add(this);
  }

  bool isChatActivelyStreaming(String chatId) {
    return isChatStreaming(chatId);
  }

  ChatStreamingState? getChatStreamingState(String chatId) {
    return streamingStates[chatId];
  }

  Future<String> generateTitle(String firstMessage) async {
    return _repository.generateTitle(firstMessage);
  }

  Future<void> updateLastUserMessage(String mergedContent) async {
    if (_messages.isEmpty) return;
    final lastUserIdx =
        _messages.lastIndexWhere((m) => m.role == MessageRole.user);
    if (lastUserIdx < 0) return;
    final lastMsg = _messages[lastUserIdx];
    final updatedMsg = ChatMessage(
      id: lastMsg.id,
      chatId: lastMsg.chatId,
      role: lastMsg.role,
      content: mergedContent,
      timestamp: lastMsg.timestamp,
      audioPath: lastMsg.audioPath,
    );
    _messages[lastUserIdx] = updatedMsg;
    notifyListeners();

    final chatId = _currentChat?.id;
    if (chatId != null) {
      try {
        await _repository.updateMessageContent(
          chatId: chatId,
          messageId: lastMsg.id,
          newContent: mergedContent,
        );
      } catch (e) {
        debugPrint('更新用户消息内容失败: $e');
      }
    }
  }

  @override
  void dispose() {
    disposeStreaming();
    _stateController.close();
    super.dispose();
  }
}
