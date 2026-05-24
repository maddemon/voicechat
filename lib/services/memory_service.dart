import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:openai_dart/openai_dart.dart' as oai;

import '../config/app_config.dart';
import '../database/daos/memory_dao.dart';
import '../database/database.dart';
import '../domain/models/memory.dart';
import '../services/embedding_service.dart';

typedef LlmCall = Future<String> Function({
  required List<oai.ChatMessage> messages,
  required String model,
  double temperature,
});

typedef IsLlmAvailable = bool Function();

class MemoryService {
  final MemoryDao _dao;
  final LlmCall _llmCall;
  final IsLlmAvailable _isLlmAvailable;
  EmbeddingService _embeddingService;

  static const int _memoryGenerationInterval = 5;
  static const int _maxEmbeddingTextLength = 2048;

  int _turnCountSinceLastGeneration = 0;
  List<(String id, List<double> vec)>? _embeddingCache;

  MemoryService({
    required MemoryDao memoryDao,
    required LlmCall llmCall,
    required IsLlmAvailable isLlmAvailable,
    required EmbeddingService embeddingService,
  })  : _dao = memoryDao,
        _llmCall = llmCall,
        _isLlmAvailable = isLlmAvailable,
        _embeddingService = embeddingService;

  void clearEmbeddingCache() {
    _embeddingCache = null;
  }

  void updateEmbeddingService(EmbeddingService embeddingService) {
    _embeddingService = embeddingService;
    clearEmbeddingCache();
  }

  Future<void> generateMemory({
    required String chatId,
    required String chatSummary,
    required String recentMessages,
    String? projectId,
  }) async {
    if (!_isLlmAvailable()) return;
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

    try {
      if (_embeddingService.isConfigured) {
        for (final m in memories) {
          unawaited(_embedAndSave(m.id, m.content, _embeddingService));
        }
      }
    } catch (_) {}
  }

  Future<void> _embedAndSave(
    String memoryId,
    String content,
    EmbeddingService embeddingService,
  ) async {
    try {
      final text = content.length > _maxEmbeddingTextLength
          ? content.substring(0, _maxEmbeddingTextLength)
          : content;
      final vec = await embeddingService.embed(text);
      final json = jsonEncode({
        'm': embeddingService.model,
        'v': vec,
      });
      await _dao.updateEmbeddingJson(memoryId, json);
      _embeddingCache?.add((memoryId, vec));
    } catch (e) {
      debugPrint('MemoryService._embedAndSave error: $e');
    }
  }

  Future<List<MemoryRow>> search(String? projectId, String query,
      {int limit = 5}) async {
    try {
      final embeddingService = _embeddingService;
      if (embeddingService.isConfigured) {
        return await _vectorSearch(
          projectId,
          query,
          embeddingService,
          limit: limit,
        );
      }
    } catch (_) {}

    return await _keywordSearch(projectId, query, limit: limit);
  }

  Future<List<MemoryRow>> _vectorSearch(
    String? projectId,
    String query,
    EmbeddingService embeddingService, {
    int limit = 5,
  }) async {
    try {
      final queryText = query.length > _maxEmbeddingTextLength
          ? query.substring(0, _maxEmbeddingTextLength)
          : query;
      final queryVec = await embeddingService.embed(queryText);

      _embeddingCache ??= await _loadEmbeddingCache(
        embeddingService.model,
        embeddingService.dimension,
      );

      final scored = <(double score, String id)>[];
      for (final entry in _embeddingCache!) {
        final score = EmbeddingService.dotProduct(queryVec, entry.$2);
        scored.add((score, entry.$1));
      }
      scored.sort((a, b) => b.$1.compareTo(a.$1));

      final topIds = scored.take(limit).map((e) => e.$2).toSet();
      if (topIds.isEmpty) return [];

      final results = <MemoryRow>[];
      for (final id in topIds) {
        final row = await _dao.getById(id);
        if (row != null) {
          if (projectId == null || row.projectId == projectId) {
            results.add(row);
          }
        }
      }

      for (final r in results) {
        await _dao.updateLastAccessedAt(r.id);
      }
      return results;
    } catch (e) {
      debugPrint('MemoryService._vectorSearch error: $e, fallback to keyword');
      return await _keywordSearch(projectId, query, limit: limit);
    }
  }

  Future<List<(String id, List<double> vec)>> _loadEmbeddingCache(
    String currentModel,
    int? expectedDimension,
  ) async {
    final rows = await _dao.getAllWithEmbedding();
    final cache = <(String id, List<double> vec)>[];
    for (final row in rows) {
      if (row.embeddingJson == null) continue;
      try {
        final data = jsonDecode(row.embeddingJson!) as Map<String, dynamic>;
        final m = data['m'] as String?;
        final v = (data['v'] as List).cast<double>();
        if (m != currentModel) continue;
        if (expectedDimension != null && v.length != expectedDimension) {
          continue;
        }
        cache.add((row.id, v));
      } catch (_) {}
    }
    return cache;
  }

  Future<List<MemoryRow>> _keywordSearch(
    String? projectId,
    String query, {
    int limit = 5,
  }) async {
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

    final row = MemoryRow(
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

    try {
      final embeddingService = _embeddingService;
      if (embeddingService.isConfigured) {
        unawaited(_embedAndSave(memory.id, content, embeddingService));
      }
    } catch (_) {}

    return row;
  }

  Future<void> forgetBySource(String source, String sourceId) async {
    await _dao.deleteBySource(source, sourceId);
  }

  Future<void> forgetById(String id) async {
    await _dao.deleteById(id);
  }

  Future<List<MemoryRow>> getAll() async {
    return await _dao.getAll();
  }

  Future<void> updateContent(String id, String content) async {
    await _dao.updateContent(id, content);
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

  Stream<(int done, int total)> rebuildAllEmbeddings() async* {
    final embeddingService = _embeddingService;
    if (!embeddingService.isConfigured) return;

    final memories = await _dao.selectWithoutEmbedding();
    final total = memories.length;
    var done = 0;
    const pageSize = 20;

    for (var i = 0; i < memories.length; i += pageSize) {
      final batch = memories.sublist(i, min(i + pageSize, memories.length));
      try {
        final texts = batch.map((m) {
          final text = m.content.length > _maxEmbeddingTextLength
              ? m.content.substring(0, _maxEmbeddingTextLength)
              : m.content;
          return text;
        }).toList();
        final vecs = await embeddingService.embedBatch(texts);
        for (var j = 0; j < batch.length && j < vecs.length; j++) {
          final json = jsonEncode({
            'm': embeddingService.model,
            'v': vecs[j],
          });
          await _dao.updateEmbeddingJson(batch[j].id, json);
        }
        done += batch.length;
      } catch (e) {
        debugPrint('MemoryService.rebuildAllEmbeddings batch error: $e');
        done += batch.length;
      }
      yield (done, total);
    }

    clearEmbeddingCache();
  }
}
