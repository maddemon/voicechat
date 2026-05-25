import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'dart:developer' as developer;

import '../../config/model_registry.dart';
import '../../database/database.dart';
import '../../domain/models/provider_config.dart';

class ProviderConfigDao {
  final AppDatabase _db;

  ProviderConfigDao(this._db);

  Future<List<ProviderConfig>> getAll() async {
    final query = _db.select(_db.providerConfigs);
    final rows = await query.get();
    return rows.map(_toDomain).toList();
  }

  Future<ProviderConfig?> getById(String id) async {
    final query = _db.select(_db.providerConfigs)
      ..where((t) => t.id.equals(id));
    final row = await query.getSingleOrNull();
    return row != null ? _toDomain(row) : null;
  }

  Future<ProviderConfig?> getByModelId(String modelId) async {
    final all = await getAll();
    developer.log('getByModelId 查找模型: $modelId', name: 'ProviderConfigDao');
    developer.log(
        '所有配置: ${all.map((c) => '${c.name} -> models: ${c.modelIds}').join(', ')}',
        name: 'ProviderConfigDao');
    try {
      final result = all.firstWhere((c) => c.modelIds.contains(modelId));
      developer.log('找到匹配的配置: ${result.name}', name: 'ProviderConfigDao');
      return result;
    } catch (_) {
      developer.log('未找到模型 $modelId 的配置', name: 'ProviderConfigDao');
      return null;
    }
  }

  Future<ProviderConfig> insert({
    required String name,
    required String baseUrl,
    required String apiKey,
  }) async {
    final id = const Uuid().v4();
    final providerId = name.trim().toLowerCase();
    developer.log('插入厂商配置 - name: $name, providerId: $providerId',
        name: 'ProviderConfigDao');

    final matchedModels = ModelRegistry.models.values
        .where((m) => m.providerId == providerId)
        .map((m) => m.id)
        .toList();

    developer.log('匹配的模型: ${matchedModels.join(', ')}',
        name: 'ProviderConfigDao');

    await _db.into(_db.providerConfigs).insert(ProviderConfigsCompanion(
          id: Value(id),
          name: Value(name),
          baseUrl: Value(baseUrl),
          apiKey: Value(apiKey),
          modelIdsJson: Value(jsonEncode(matchedModels)),
          createdAt: Value(DateTime.now()),
        ));
    return ProviderConfig(
      id: id,
      name: name,
      baseUrl: baseUrl,
      apiKey: apiKey,
      modelIds: matchedModels,
    );
  }

  Future<void> update(ProviderConfig config) async {
    await (_db.update(_db.providerConfigs)
          ..where((t) => t.id.equals(config.id)))
        .write(ProviderConfigsCompanion(
      name: Value(config.name),
      baseUrl: Value(config.baseUrl),
      apiKey: Value(config.apiKey),
      modelIdsJson: Value(jsonEncode(config.modelIds)),
    ));
  }

  Future<void> delete(String id) async {
    await (_db.delete(_db.providerConfigs)..where((t) => t.id.equals(id))).go();
  }

  ProviderConfig _toDomain(ProviderConfigRow row) {
    final modelIds = <String>[];
    try {
      final decoded = jsonDecode(row.modelIdsJson);
      if (decoded is List) {
        modelIds.addAll(decoded.cast<String>());
      }
    } catch (_) {}
    return ProviderConfig(
      id: row.id,
      name: row.name,
      baseUrl: row.baseUrl,
      apiKey: row.apiKey,
      modelIds: modelIds,
    );
  }
}
