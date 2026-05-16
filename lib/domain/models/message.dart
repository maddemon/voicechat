import 'package:uuid/uuid.dart';

enum MessageRole { user, assistant }

class ChatMessage {
  final String id;
  final String projectId;
  final MessageRole role;
  final String content;
  final DateTime timestamp;
  final String? audioPath;

  ChatMessage({
    String? id,
    required this.projectId,
    required this.role,
    required this.content,
    DateTime? timestamp,
    this.audioPath,
  })  : id = id ?? const Uuid().v4(),
        timestamp = timestamp ?? DateTime.now();

  Map<String, String> toLLMMessage() {
    return {
      'role': role == MessageRole.user ? 'user' : 'assistant',
      'content': content,
    };
  }
}

List<Map<String, String>> buildContextMessages({
  required String systemPrompt,
  required List<ChatMessage> history,
  required String currentUserMessage,
  int maxHistoryLength = 20,
}) {
  final messages = <Map<String, String>>[];
  if (systemPrompt.isNotEmpty) {
    messages.add({'role': 'system', 'content': systemPrompt});
  }
  final recentHistory = history.length > maxHistoryLength
      ? history.sublist(history.length - maxHistoryLength)
      : history;
  for (final msg in recentHistory) {
    messages.add(msg.toLLMMessage());
  }
  messages.add({'role': 'user', 'content': currentUserMessage});
  return messages;
}