import 'package:flutter/foundation.dart';

import '../../domain/models/message.dart' as domain;
import '../../services/memory_service.dart';
import '../chat_provider.dart' show ChatProvider;

class VoiceChatMemoryHandler {
  MemoryService? _memoryService;

  void bind(MemoryService memoryService) {
    _memoryService = memoryService;
  }

  Future<void> autoGenerateMemory(ChatProvider? chatProvider) async {
    try {
      final memoryService = _memoryService;
      if (memoryService == null) return;
      if (!memoryService.shouldGenerateMemory()) return;

      final chat = chatProvider?.currentChat;
      if (chat == null) return;

      final summary = chat.summary;
      if (summary.isEmpty) return;

      final messages = chatProvider!.messages;
      final recentCount = messages.length > 10 ? 10 : messages.length;
      final recentMessages = messages
          .skip(messages.length - recentCount)
          .map((m) =>
              '${m.role == domain.MessageRole.user ? '用户' : 'AI'}：${m.content}')
          .join('\n');

      await memoryService.generateMemory(
        chatId: chat.id,
        chatSummary: summary,
        recentMessages: recentMessages,
        projectId: chat.projectId,
      );

      memoryService.resetTurnCount();
    } catch (e) {
      debugPrint('自动记忆生成失败: $e');
    }
  }
}
