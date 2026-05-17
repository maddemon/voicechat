import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/repositories/chat_repository.dart';
import '../domain/models/message.dart';
import '../domain/models/project.dart';

enum ChatState { idle, loading, streaming, error }

class ChatProvider extends ChangeNotifier {
  final ChatRepository _repository;
  final _stateController = StreamController<ChatProvider>.broadcast();

  List<ChatMessage> _messages = [];
  ChatState _state = ChatState.idle;
  String _currentStreamingContent = '';
  String _errorMessage = '';
  StreamSubscription<String>? _streamSubscription;

  ChatProvider({required ChatRepository repository})
      : _repository = repository;

  void updateApiKey(String apiKey) {
    _repository.setApiKey(apiKey);
  }

  List<ChatMessage> get messages => _messages;
  ChatState get state => _state;
  String get currentStreamingContent => _currentStreamingContent;
  String get errorMessage => _errorMessage;

  Stream<ChatProvider> get stream => _stateController.stream;

  void _notify() {
    notifyListeners();
    _stateController.add(this);
  }

  Future<void> loadMessages(String projectId) async {
    _state = ChatState.loading;
    _notify();

    try {
      _messages = await _repository.getHistory(projectId);
    } catch (e) {
      _errorMessage = '加载消息失败: $e';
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

    final effectiveProject = project ?? Project(name: 'default', systemPrompt: '');

    final userMessage = await _repository.saveUserMessage(
      projectId: effectiveProject.id,
      content: content.trim(),
      audioPath: audioPath,
    );
    _messages.add(userMessage);
    _state = ChatState.streaming;
    _currentStreamingContent = '';
    _notify();

    try {
      final history =
          _messages.where((m) => m.id != userMessage.id).toList();

      final stream = _repository.chatStream(
        project: effectiveProject,
        history: history,
        userMessage: content.trim(),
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
              projectId: effectiveProject.id,
              content: _currentStreamingContent,
            );
            _messages.add(assistantMessage);
          }
          _currentStreamingContent = '';
          _state = ChatState.idle;
          _notify();
        },
        onError: (error) {
          _errorMessage = 'AI 响应出错: $error';
          _state = ChatState.error;
          _notify();
        },
      );
    } catch (e) {
      _errorMessage = '发送消息失败: $e';
      _state = ChatState.error;
      _notify();
    }
  }

  Future<void> sendAudioMessage({
    required Project? project,
    required String audioPath,
  }) async {
    String content;
    try {
      content = await _repository.transcribeAudio(audioPath);
    } catch (e) {
      debugPrint('语音识别失败: $e');
      content = '';
    }
    if (content.isEmpty) {
      content = '[语音消息]';
    }
    await sendMessage(project: project, content: content, audioPath: audioPath);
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
