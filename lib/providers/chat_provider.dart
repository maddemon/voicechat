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
  String _currentStreamingReasoning = '';
  String _errorMessage = '';
  String _lastGeneratedTitle = '';
  Chat? _currentChat;
  List<Chat> _chats = [];
  StreamSubscription<String>? _streamSubscription;
  Timer? _typingTimer;
  final StringBuffer _tokenBuffer = StringBuffer();
  final StringBuffer _reasoningBuffer = StringBuffer();
  bool _isInThinkTag = false;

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
  String get currentStreamingReasoning => _currentStreamingReasoning;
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
    _currentStreamingReasoning = '';
    _lastGeneratedTitle = '';
    _isInThinkTag = false;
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
          _processToken(token);
          _startTypingAnimation();
        },
        onDone: () async {
          _typingTimer?.cancel();
          if (_tokenBuffer.isNotEmpty || _reasoningBuffer.isNotEmpty) {
            _flushBuffers();
          }
          if (_currentStreamingContent.isNotEmpty ||
              _currentStreamingReasoning.isNotEmpty) {
            final fullContent = _currentStreamingReasoning.isNotEmpty
                ? '<think>$_currentStreamingReasoning</think>\n\n$_currentStreamingContent'
                : _currentStreamingContent;
            final assistantMessage =
                await _repository.saveAssistantMessage(
              chatId: chatId,
              content: fullContent,
            );
            _messages.add(assistantMessage);
          }
          _currentStreamingContent = '';
          _currentStreamingReasoning = '';
          _state = ChatState.idle;
          _notify();

          unawaited(_repository.updateChatSummary(chatId));
        },
        onError: (error, stackTrace) {
          _typingTimer?.cancel();
          _tokenBuffer.clear();
          _reasoningBuffer.clear();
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

  void _processToken(String token) {
    if (token.isEmpty) return;

    var remaining = token;

    while (remaining.isNotEmpty) {
      if (!_isInThinkTag) {
        final thinkStart = remaining.indexOf('<think>');
        if (thinkStart == -1) {
          _tokenBuffer.write(remaining);
          remaining = '';
        } else {
          if (thinkStart > 0) {
            _tokenBuffer.write(remaining.substring(0, thinkStart));
          }
          remaining = remaining.substring(thinkStart + 7);
          _isInThinkTag = true;
        }
      } else {
        final thinkEnd = remaining.indexOf('</think>');
        if (thinkEnd == -1) {
          _reasoningBuffer.write(remaining);
          remaining = '';
        } else {
          _reasoningBuffer.write(remaining.substring(0, thinkEnd));
          remaining = remaining.substring(thinkEnd + 8);
          _isInThinkTag = false;
        }
      }
    }
  }

  void _flushBuffers() {
    if (_tokenBuffer.isNotEmpty) {
      _currentStreamingContent += _tokenBuffer.toString();
      _tokenBuffer.clear();
    }
    if (_reasoningBuffer.isNotEmpty) {
      _currentStreamingReasoning += _reasoningBuffer.toString();
      _reasoningBuffer.clear();
    }
    _notify();
  }

  void _startTypingAnimation() {
    if (_typingTimer?.isActive ?? false) return;

    _typingTimer = Timer.periodic(
      const Duration(milliseconds: 30),
      (timer) {
        final hasContent = _tokenBuffer.isNotEmpty;
        final hasReasoning = _reasoningBuffer.isNotEmpty;

        if (!hasContent && !hasReasoning) {
          timer.cancel();
          return;
        }

        if (hasReasoning) {
          final bufferText = _reasoningBuffer.toString();
          final char = bufferText.substring(0, 1);
          final remaining = bufferText.substring(1);
          _currentStreamingReasoning += char;
          _reasoningBuffer
            ..clear()
            ..write(remaining);
        }

        if (hasContent) {
          final bufferText = _tokenBuffer.toString();
          final char = bufferText.substring(0, 1);
          final remaining = bufferText.substring(1);
          _currentStreamingContent += char;
          _tokenBuffer
            ..clear()
            ..write(remaining);
        }

        _notify();
      },
    );
  }

  void cancelStreaming() {
    _streamSubscription?.cancel();
    _streamSubscription = null;
    _typingTimer?.cancel();
    _tokenBuffer.clear();
    _reasoningBuffer.clear();
    _currentStreamingContent = '';
    _currentStreamingReasoning = '';
    _state = ChatState.idle;
    _notify();
  }

  @override
  void dispose() {
    _streamSubscription?.cancel();
    _typingTimer?.cancel();
    _stateController.close();
    super.dispose();
  }
}