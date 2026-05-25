import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:developer' as developer;

import '../../config/model_registry.dart';
import '../../database/daos/provider_config_dao.dart';
import '../../domain/models/provider_config.dart';
import '../../injection.dart';
import '../../providers/settings_provider.dart';
import 'provider_config_card.dart';

class SettingsLlmScreen extends StatefulWidget {
  const SettingsLlmScreen({super.key});

  @override
  State<SettingsLlmScreen> createState() => _SettingsLlmScreenState();
}

class _SettingsLlmScreenState extends State<SettingsLlmScreen> {
  final _dao = getIt<ProviderConfigDao>();
  List<ProviderConfig> _providers = [];
  Set<String> _configuredProviderIds = {};

  @override
  void initState() {
    super.initState();
    _loadProviders();
  }

  Future<void> _loadProviders() async {
    final providers = await _dao.getAll();
    if (mounted) {
      setState(() {
        _providers = providers;
        _configuredProviderIds = providers
            .map((p) {
              final lower = p.name.trim().toLowerCase();
              return ModelRegistry.providerDisplayNames.keys.contains(lower)
                  ? lower
                  : '';
            })
            .where((s) => s.isNotEmpty)
            .toSet();
      });
    }
  }

  Future<void> _showAddDialog({ProviderConfig? existingConfig}) async {
    developer.log('开始显示${existingConfig != null ? "编辑" : "添加"}厂商对话框',
        name: 'SettingsLlmScreen');
    final allProviders = ModelRegistry.providerDisplayNames.entries.toList();

    // 如果是编辑模式，找到对应的 providerId
    String selectedProviderId;
    if (existingConfig != null) {
      final lowerName = existingConfig.name.trim().toLowerCase();
      selectedProviderId =
          ModelRegistry.providerDisplayNames.keys.contains(lowerName)
              ? lowerName
              : allProviders.first.key;
    } else {
      selectedProviderId = allProviders.first.key;
    }

    final formKey = GlobalKey<FormState>();
    final keyController = TextEditingController(text: existingConfig?.apiKey);
    final urlController = TextEditingController(
      text: existingConfig?.baseUrl ??
          ModelRegistry.getDefaultBaseUrl(selectedProviderId) ??
          '',
    );

    final result = await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          developer.log('构建对话框内容', name: 'SettingsLlmScreen');
          final isConfigured =
              _configuredProviderIds.contains(selectedProviderId);

          return AlertDialog(
            title: Text(existingConfig != null ? '编辑厂商' : '添加厂商'),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      value: selectedProviderId,
                      items: allProviders.map((e) {
                        final isThisConfigured =
                            _configuredProviderIds.contains(e.key);
                        return DropdownMenuItem<String>(
                          value: e.key,
                          enabled: existingConfig == null ||
                              e.key == selectedProviderId,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(e.value,
                                    overflow: TextOverflow.ellipsis),
                              ),
                              if (isThisConfigured &&
                                  e.key != selectedProviderId)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8.0),
                                  child: Icon(Icons.check_circle,
                                      size: 16,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .outline),
                                ),
                            ],
                          ),
                        );
                      }).toList(),
                      decoration: const InputDecoration(
                        labelText: '选择厂商',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          selectedProviderId = value;
                          urlController.text =
                              ModelRegistry.getDefaultBaseUrl(value) ?? '';
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: urlController,
                      readOnly: existingConfig != null,
                      decoration: InputDecoration(
                        labelText: 'API 地址',
                        border: const OutlineInputBorder(),
                        helperText: existingConfig != null ? '编辑模式下不可修改' : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: keyController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'API Key',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          v?.trim().isEmpty == true ? '请输入 API Key' : null,
                    ),
                    if (isConfigured) ...[
                      const SizedBox(height: 8),
                      Text(
                        '该厂商已配置，再次添加会覆盖旧的 API Key',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.orange,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () {
                  if (formKey.currentState?.validate() == true) {
                    final displayName =
                        ModelRegistry.providerDisplayNames[selectedProviderId]!;
                    final baseUrl =
                        ModelRegistry.getDefaultBaseUrl(selectedProviderId)!;
                    final apiKey = keyController.text.trim();

                    if (existingConfig != null) {
                      // 编辑模式：更新现有配置
                      _dao
                          .update(existingConfig.copyWith(
                        name: displayName,
                        baseUrl: baseUrl,
                        apiKey: apiKey,
                      ))
                          .then((_) {
                        if (mounted) _loadProviders();
                      });
                    } else if (isConfigured) {
                      // 添加模式但已存在：覆盖旧配置
                      _dao.getAll().then((configs) {
                        final existing = configs.firstWhere(
                          (c) =>
                              c.name.trim().toLowerCase() ==
                              displayName.toLowerCase(),
                          orElse: () => configs.first,
                        );
                        return _dao.update(existing.copyWith(
                          name: displayName,
                          baseUrl: baseUrl,
                          apiKey: apiKey,
                        ));
                      }).then((_) {
                        if (mounted) _loadProviders();
                      });
                    } else {
                      // 添加新模式
                      _dao
                          .insert(
                              name: displayName,
                              baseUrl: baseUrl,
                              apiKey: apiKey)
                          .then((newConfig) {
                        if (mounted) {
                          setState(() => _providers.add(newConfig));
                          _loadProviders();
                        }
                      });
                    }
                    Navigator.of(ctx).pop();
                  }
                },
                child: Text(existingConfig != null ? '保存' : '添加'),
              ),
            ],
          );
        },
      ),
    );

    developer.log('对话框关闭，结果: $result', name: 'SettingsLlmScreen');
  }

  Future<void> _deleteProvider(ProviderConfig config) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除厂商'),
        content: Text('确定要删除 "${config.name}" 吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _dao.delete(config.id);
      await _loadProviders();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('大模型配置')),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          ..._providers.map(
            (config) => Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: ProviderConfigCard(
                config: config,
                onEdit: () => _showAddDialog(existingConfig: config),
                onDelete: () => _deleteProvider(config),
              ),
            ),
          ),
          if (_providers.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.auto_awesome,
                          size: 48, color: theme.colorScheme.outline),
                      const SizedBox(height: 16),
                      Text('尚未添加任何厂商', style: theme.textTheme.bodyLarge),
                      const SizedBox(height: 8),
                      Text(
                        '点击下方按钮选择厂商并粘贴 API Key',
                        style: TextStyle(color: theme.colorScheme.outline),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _showAddDialog,
            icon: const Icon(Icons.add),
            label: const Text('添加厂商'),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text('高级选项', style: theme.textTheme.titleMedium),
                ),
                Consumer<SettingsProvider>(
                  builder: (context, provider, _) {
                    final enabled = provider.settings.deepThinkingEnabled;
                    return SwitchListTile(
                      title: const Text('深度思考'),
                      subtitle: const Text('启用后模型会展示思考过程'),
                      value: enabled,
                      onChanged: (value) async {
                        await provider.updateDeepThinkingEnabled(value);
                      },
                    );
                  },
                ),
                Consumer<SettingsProvider>(
                  builder: (context, provider, _) {
                    final enabled = provider.settings.contextInjectionEnabled;
                    return SwitchListTile(
                      title: const Text('上下文注入'),
                      subtitle: const Text('启用后 AI 会自动搜索并注入相关长期记忆'),
                      value: enabled,
                      onChanged: (value) async {
                        await provider.updateContextInjectionEnabled(value);
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
