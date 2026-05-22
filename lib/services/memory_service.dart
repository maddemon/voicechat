import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:openai_dart/openai_dart.dart' as oai;

import '../config/app_config.dart';
import '../database/daos/memory_dao.dart';
import '../database/database.dart';
import '../domain/models/memory.dart';

typedef LlmCall = Future<String> Function({
  required List<oai.ChatMessage> messages,
  required String model,
  double temperature,
});

class MemoryService {
  final MemoryDao _dao;
  final LlmCall _llmCall;

  static const int _memoryGenerationInterval = 5;

  int _turnCountSinceLastGeneration = 0;

  MemoryService({
    required MemoryDao memoryDao,
    required LlmCall llmCall,
  })  : _dao = memoryDao,
        _llmCall = llmCall;

  Future<void> generateMemory({
    required String chatId,
    required String chatSummary,
    required String recentMessages,
    String? projectId,
  }) async {
    try {
      final prompt = '从以下对话中提取值得长期记住的关键信息。\n'
          '每条信息一行，格式：内容 | 关键词1,关键词2,关键词3\n'
          '只提取重要的事实、偏好、结论，忽略日常寒暄和临时性内容。\n\n'
          '对话摘要：$chatSummary\n\n'
          '最近对话：$recentMessages';

      final result = await _llmCall(
        messages: [
          oai.ChatMessage.system(
            '你是一个记忆提取助手。从对话中提取值得长期记住的关键信息。',
          ),
          oai.ChatMessage.user(prompt),
        ],
        model: AppConfig.defaultModel,
        temperature: 0.3,
      );

      final lines = result.trim().split('\n').where((l) => l.trim().isNotEmpty);
      if (lines.isEmpty) return;

      final memories = <MemoriesCompanion>[];
      final now = DateTime.now();

      for (final line in lines) {
        final parts = line.split('|');
        final content = parts[0].trim();
        if (content.isEmpty) continue;

        final keywords = parts.length > 1 ? parts[1].trim() : null;
        final memory = Memory(
          projectId: projectId,
          type: _inferType(content),
          content: content,
          keywords: keywords,
          source: MemorySource.chatSummary,
          sourceId: chatId,
        );

        memories.add(MemoriesCompanion.insert(
          id: memory.id,
          projectId: Value(memory.projectId),
          type: memory.type.name,
          content: memory.content,
          keywords: Value(memory.keywords),
          source: memory.source.dbName,
          sourceId: Value(memory.sourceId),
          importance: Value(memory.importance),
          createdAt: memory.createdAt,
          lastAccessedAt: memory.lastAccessedAt,
        ));
      }

      if (memories.isNotEmpty) {
        await _dao.deleteBySource('chat_summary', chatId);
        await _dao.createBatch(memories);
      }
    } catch (e) {
      debugPrint('MemoryService.generateMemory error: $e');
    }
  }

  MemoryType _inferType(String content) {
    if (content.contains('喜欢') ||
        content.contains('偏好') ||
        content.contains('习惯')) {
      return MemoryType.preference;
    }
    if (content.contains('总结') || content.contains('结论')) {
      return MemoryType.summary;
    }
    if (content.contains('发现') || content.contains('洞察')) {
      return MemoryType.insight;
    }
    return MemoryType.fact;
  }

  Future<void> storeMemories({
    required String? projectId,
    required List<Memory> memories,
    required MemorySource source,
    String? sourceId,
  }) async {
    final companions = memories.map((m) {
      return MemoriesCompanion.insert(
        id: m.id,
        projectId: Value(m.projectId ?? projectId),
        type: m.type.name,
        content: m.content,
        keywords: Value(m.keywords),
        source: m.source.dbName,
        sourceId: Value(m.sourceId ?? sourceId),
        importance: Value(m.importance),
        createdAt: m.createdAt,
        lastAccessedAt: m.lastAccessedAt,
      );
    }).toList();
    await _dao.createBatch(companions);
  }

  Future<List<MemoryRow>> search(String? projectId, String query,
      {int limit = 5}) async {
    if (projectId != null) {
      final results =
          await _dao.search(query, projectId: projectId, limit: limit);
      for (final r in results) {
        await _dao.updateLastAccessedAt(r.id);
      }
      return results;
    }
    final results = await _dao.searchGlobal(query, limit: limit);
    for (final r in results) {
      await _dao.updateLastAccessedAt(r.id);
    }
    return results;
  }

  Future<List<MemoryRow>> searchGlobal(String query, {int limit = 5}) async {
    return await _dao.searchGlobal(query, limit: limit);
  }

  Future<MemoryRow> addFavorite({
    required String? projectId,
    required String content,
    String? keywords,
  }) async {
    final now = DateTime.now();
    final memory = Memory(
      projectId: projectId,
      type: MemoryType.favorite,
      content: content,
      keywords: keywords,
      source: MemorySource.userFavorite,
      importance: 0.8,
    );

    await _dao.create(MemoriesCompanion.insert(
      id: memory.id,
      projectId: Value(memory.projectId),
      type: memory.type.name,
      content: memory.content,
      keywords: Value(memory.keywords),
      source: memory.source.dbName,
      sourceId: Value(memory.sourceId),
      importance: Value(memory.importance),
      createdAt: memory.createdAt,
      lastAccessedAt: memory.lastAccessedAt,
    ));

    return MemoryRow(
      id: memory.id,
      projectId: memory.projectId,
      type: memory.type.name,
      content: memory.content,
      keywords: memory.keywords,
      source: memory.source.dbName,
      sourceId: memory.sourceId,
      embeddingJson: null,
      importance: memory.importance,
      createdAt: now,
      lastAccessedAt: now,
    );
  }

  Future<void> forgetBySource(String source, String sourceId) async {
    await _dao.deleteBySource(source, sourceId);
  }

  Future<void> forgetById(String id) async {
    await _dao.deleteById(id);
  }

  Future<List<MemoryRow>> getRecent(String? projectId, {int limit = 10}) async {
    return await _dao.getRecent(projectId, limit: limit);
  }

  Future<List<MemoryRow>> getImportant(String? projectId,
      {double minImportance = 0.5, int limit = 20}) async {
    return await _dao.getImportant(projectId,
        minImportance: minImportance, limit: limit);
  }

  Future<void> decayStaleMemories({
    Duration staleThreshold = const Duration(days: 30),
    double decayTo = 0.3,
  }) async {
    final stale = await _dao.getStale(staleThreshold: staleThreshold);
    for (final m in stale) {
      await _dao.updateImportance(m.id, decayTo);
    }
  }

  bool shouldGenerateMemory() {
    _turnCountSinceLastGeneration++;
    return _turnCountSinceLastGeneration >= _memoryGenerationInterval;
  }

  void resetTurnCount() {
    _turnCountSinceLastGeneration = 0;
  }
}
