import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/repositories/chat_repository.dart';
import '../domain/models/chat.dart';
import '../domain/models/message.dart';
import '../domain/models/project.dart';
import '../domain/models/settings.dart';
import '../utils/error_handler.dart';


enum ChatState { idle, loading, streaming, error }

class ChatProvider extends ChangeNotifier {
  final ChatRepository _repository;
  final _stateController = StreamController<ChatProvider>.broadcast();

  List<ChatMessage> _messages = [];
  ChatState _state = ChatState.idle;
  String _currentStreamingContent = '';
  String _errorMessage = '';
  String _lastGeneratedTitle = '';
  Chat? _currentChat;
  List<Chat> _chats = [];
  StreamSubscription<String>? _streamSubscription;

  ChatProvider({required ChatRepository repository})
      : _repository = repository;

  // ─── 封装方法：替代 View 层直接访问 Repository ───
  Future<Chat?> getChat(String chatId) => _repository.getChat(chatId);
  Future<List<Chat>> getRecentChats(int limit) => _repository.getRecentChats(limit);

  Future<bool> isChatEmpty(String chatId) async {
    try {
      final messages = await _repository.getHistory(chatId);
      return messages.isEmpty;
    } catch (e) {
      return false;
    }
  }

  void updateApiKey(String apiKey) {
    _repository.setApiKey(apiKey);
  }

  void updateSearchConfig(AppSettings settings) {
    _repository.updateSearchConfig(
      searchEngine: settings.searchEngine,
      searchApiKey: settings.searchApiKey,
    );
  }

  List<ChatMessage> get messages => _messages;
  ChatState get state => _state;
  String get currentStreamingContent => _currentStreamingContent;
  String get errorMessage => _errorMessage;
  String get lastGeneratedTitle => _lastGeneratedTitle;
  Chat? get currentChat => _currentChat;
  List<Chat> get chats => _chats;

  Stream<ChatProvider> get stream => _stateController.stream;

  void _notify() {
    notifyListeners();
    _stateController.add(this);
  }

  Future<void> loadChats(String? projectId) async {
    try {
      _chats = await _repository.getChats(projectId);
      _notify();
    } catch (e, stackTrace) {
      _errorMessage = ErrorHandler.handleError(e, stackTrace);
      _state = ChatState.error;
      _notify();
    }
  }

  Future<Chat> createChat({String? projectId}) async {
    final chat = await _repository.createChat(projectId: projectId);
    _chats.insert(0, chat);
    _currentChat = chat;
    _messages = [];
    _state = ChatState.idle;
    _notify();
    return chat;
  }

  Future<void> switchChat(Chat chat) async {
    _currentChat = chat;
    await loadMessages();
  }

  Future<void> deleteChat(String chatId) async {
    await _repository.deleteChat(chatId);
    _chats.removeWhere((c) => c.id == chatId);
    if (_currentChat?.id == chatId) {
      _currentChat = null;
      _messages = [];
    }
    _notify();
  }

  void clearCurrentChat() {
    _currentChat = null;
    _messages = [];
    _notify();
  }

  Future<void> loadMessages() async {
    if (_currentChat == null) return;
    _state = ChatState.loading;
    _notify();

    try {
      _messages = await _repository.getHistory(_currentChat!.id);
      _state = ChatState.idle;
    } catch (e, stackTrace) {
      _errorMessage = ErrorHandler.handleError(e, stackTrace);
      _state = ChatState.error;
    }

    _notify();
  }

  Future<void> sendMessage({
    required Project? project,
    required String content,
    String? audioPath,
  }) async {
    if (content.trim().isEmpty && audioPath == null) return;
    if (_currentChat == null) return;

    final chatId = _currentChat!.id;

    final userMessage = await _repository.saveUserMessage(
      chatId: chatId,
      content: content.trim(),
      audioPath: audioPath,
    );

    final isFirstMessage = _messages.isEmpty;
    _messages.add(userMessage);
    _state = ChatState.streaming;
    _currentStreamingContent = '';
    _lastGeneratedTitle = '';
    _notify();
    if (isFirstMessage) {
      _repository.generateTitle(content.trim()).then((title) {
        _lastGeneratedTitle = title;
        _repository.updateChatTitle(chatId, title);
        _currentChat = Chat(
          id: _currentChat!.id,
          projectId: _currentChat!.projectId,
          title: title,
          summary: _currentChat!.summary,
          createdAt: _currentChat!.createdAt,
          updatedAt: DateTime.now(),
        );
        _notify();
      });
    }

    try {
      final history =
          _messages.where((m) => m.id != userMessage.id).toList();

      final projectOrDefault = project ?? Project(name: 'default', systemPrompt: '');
      final hasDocuments = projectOrDefault.documents.isNotEmpty;
      final stream = hasDocuments
          ? _repository.chatStreamWithTools(
              project: projectOrDefault,
              history: history,
              userMessage: content.trim(),
              chatSummary: _currentChat?.summary,
              projectSummary: projectOrDefault.summary,
            )
          : _repository.chatStream(
              project: projectOrDefault,
              history: history,
              userMessage: content.trim(),
              chatSummary: _currentChat?.summary,
              projectSummary: projectOrDefault.summary,
            );

      _streamSubscription = stream.listen(
        (token) {
          _currentStreamingContent += token;
          _notify();
        },
        onDone: () async {
          if (_currentStreamingContent.isNotEmpty) {
            final assistantMessage =
                await _repository.saveAssistantMessage(
              chatId: chatId,
              content: _currentStreamingContent,
            );
            _messages.add(assistantMessage);
          }
          _currentStreamingContent = '';
          _state = ChatState.idle;
          _notify();

          unawaited(_repository.updateChatSummary(chatId));
        },
        onError: (error, stackTrace) {
          _errorMessage = ErrorHandler.handleError(error, stackTrace);
          _state = ChatState.error;
          _notify();
        },
      );
    } catch (e, stackTrace) {
      _errorMessage = ErrorHandler.handleError(e, stackTrace);
      _state = ChatState.error;
      _notify();
    }
  }

  Future<void> sendAudioMessage({
    required Project? project,
    required String audioPath,
    required String xunfeiAppId,
    required String xunfeiApiKey,
    required String xunfeiApiSecret,
  }) async {
    _repository.updateAsrCredentials(
      appId: xunfeiAppId,
      apiKey: xunfeiApiKey,
      apiSecret: xunfeiApiSecret,
    );

    _state = ChatState.loading;
    _errorMessage = '';
    _notify();

    String content;
    try {
      content = await _repository.transcribeAudio(audioPath);
    } catch (e, stackTrace) {
      _errorMessage = ErrorHandler.handleError(e, stackTrace);
      _state = ChatState.error;
      _notify();
      return;
    }
    if (content.isEmpty) {
      _errorMessage = '未能识别到语音内容，请重试';
      _state = ChatState.error;
      _notify();
      return;
    }
    await sendMessage(project: project, content: content, audioPath: audioPath);
  }

  Future<String> generateTitle(String firstMessage) async {
    return _repository.generateTitle(firstMessage);
  }

  void cancelStreaming() {
    _streamSubscription?.cancel();
    _streamSubscription = null;
    _currentStreamingContent = '';
    _state = ChatState.idle;
    _notify();
  }

  @override
  void dispose() {
    _streamSubscription?.cancel();
    _stateController.close();
    super.dispose();
  }
}