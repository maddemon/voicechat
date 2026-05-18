import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../domain/models/settings.dart';
import '../providers/chat_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/tts_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _apiKeyController;
  late TextEditingController _xunfeiAppIdController;
  late TextEditingController _xunfeiApiKeyController;
  late TextEditingController _xunfeiApiSecretController;
  bool _obscureApiKey = true;
  bool _obscureXunfeiKey = true;
  bool _obscureXunfeiSecret = true;
  double _ttsSpeed = 0.5;
  final _searchApiKeyController = TextEditingController();
  late SearchEngine _searchEngine;
  Timer? _saveDebounce;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>().settings;
    _apiKeyController = TextEditingController(text: settings.deepseekApiKey);
    _xunfeiAppIdController = TextEditingController(text: settings.xunfeiAppId);
    _xunfeiApiKeyController = TextEditingController(text: settings.xunfeiApiKey);
    _xunfeiApiSecretController = TextEditingController(text: settings.xunfeiApiSecret);
    _ttsSpeed = settings.ttsSpeed;
    _searchApiKeyController.text = settings.searchApiKey;
    _searchEngine = settings.searchEngine;
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _apiKeyController.dispose();
    _xunfeiAppIdController.dispose();
    _xunfeiApiKeyController.dispose();
    _xunfeiApiSecretController.dispose();
    _searchApiKeyController.dispose();
    super.dispose();
  }

  void _scheduleAutoSave() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 500), () {
      _doSave();
    });
  }

  Future<void> _doSave() async {
    try {
      final settingsProvider = context.read<SettingsProvider>();
      final ttsProvider = context.read<TtsProvider>();
      final chatProvider = context.read<ChatProvider>();
      await settingsProvider.updateSettings(
        settingsProvider.settings.copyWith(
          deepseekApiKey: _apiKeyController.text.trim(),
          xunfeiAppId: _xunfeiAppIdController.text.trim(),
          xunfeiApiKey: _xunfeiApiKeyController.text.trim(),
          xunfeiApiSecret: _xunfeiApiSecretController.text.trim(),
          ttsSpeed: _ttsSpeed,
          searchEngine: _searchEngine,
          searchApiKey: _searchApiKeyController.text.trim(),
        ),
      );
      final currentSpeed = settingsProvider.settings.ttsSpeed;
      chatProvider.updateSearchConfig(
        settingsProvider.settings.copyWith(
          searchEngine: _searchEngine,
          searchApiKey: _searchApiKeyController.text.trim(),
        ),
      );
      if (_ttsSpeed != currentSpeed) {
        await ttsProvider.setSpeed(_ttsSpeed);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('自动保存失败: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/chat'),
          ),
          title: const Text('设置'),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              _buildDeepseekCard(),
              const SizedBox(height: 16.0),
              _buildXunfeiCard(),
              const SizedBox(height: 16.0),
              _buildSearchCard(),
              const SizedBox(height: 16.0),
              _buildTtsCard(),
              const SizedBox(height: 16.0),
              _buildAboutCard(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDeepseekCard() {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: theme.colorScheme.primary),
                const SizedBox(width: 8.0),
                Text('大模型配置 (DeepSeek)', style: theme.textTheme.titleMedium),
                const Spacer(),
                Consumer<SettingsProvider>(
                  builder: (context, provider, _) {
                    final hasKey = provider.settings.deepseekApiKey.isNotEmpty;
                    final statusColor = hasKey ? Colors.green : Colors.grey;
                    final statusText = hasKey ? '已就绪' : '待配置';
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withAlpha(30),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            statusText,
                            style: TextStyle(fontSize: 12, color: statusColor),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 8.0),
            Text(
              '在 platform.deepseek.com 获取 API Key',
              style: TextStyle(color: theme.colorScheme.outline, fontSize: 13.0),
            ),
            const SizedBox(height: 12.0),
            TextField(
              controller: _apiKeyController,
              obscureText: _obscureApiKey,
              onChanged: (_) => _scheduleAutoSave(),
              decoration: InputDecoration(
                hintText: 'sk-xxxxxxxxxxxxxxxx',
                border: const OutlineInputBorder(),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        _obscureApiKey ? Icons.visibility_off : Icons.visibility,
                      ),
                      onPressed: () => setState(() => _obscureApiKey = !_obscureApiKey),
                    ),
                    if (_apiKeyController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => _apiKeyController.clear(),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12.0),
            Consumer<SettingsProvider>(
              builder: (context, settingsProvider, _) {
                return DropdownButtonFormField<String>(
                  initialValue: settingsProvider.settings.model,
                  decoration: const InputDecoration(
                    labelText: '默认模型',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'deepseek-chat',
                      child: Text('DeepSeek Chat'),
                    ),
                    DropdownMenuItem(
                      value: 'deepseek-reasoner',
                      child: Text('DeepSeek Reasoner'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      settingsProvider.updateSettings(
                        settingsProvider.settings.copyWith(model: value),
                      );
                    }
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildXunfeiCard() {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.mic, color: theme.colorScheme.primary),
                const SizedBox(width: 8.0),
                Text('语音识别配置 (讯飞)', style: theme.textTheme.titleMedium),
                const Spacer(),
                Consumer<SettingsProvider>(
                  builder: (context, provider, _) {
                    final s = provider.settings;
                    final hasCredentials = s.xunfeiAppId.isNotEmpty &&
                        s.xunfeiApiKey.isNotEmpty &&
                        s.xunfeiApiSecret.isNotEmpty;
                    final statusColor = hasCredentials ? Colors.green : Colors.grey;
                    final statusText = hasCredentials ? '已就绪' : '待配置';
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withAlpha(30),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            statusText,
                            style: TextStyle(fontSize: 12, color: statusColor),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 8.0),
            Text(
              '在 xfyun.cn 获取语音听写 API 凭证',
              style: TextStyle(color: theme.colorScheme.outline, fontSize: 13.0),
            ),
            const SizedBox(height: 12.0),
            TextField(
              controller: _xunfeiAppIdController,
              onChanged: (_) => _scheduleAutoSave(),
              decoration: const InputDecoration(
                labelText: 'App ID',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12.0),
            TextField(
              controller: _xunfeiApiKeyController,
              obscureText: _obscureXunfeiKey,
              onChanged: (_) => _scheduleAutoSave(),
              decoration: InputDecoration(
                labelText: 'API Key',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureXunfeiKey ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () => setState(() => _obscureXunfeiKey = !_obscureXunfeiKey),
                ),
              ),
            ),
            const SizedBox(height: 12.0),
            TextField(
              controller: _xunfeiApiSecretController,
              obscureText: _obscureXunfeiSecret,
              onChanged: (_) => _scheduleAutoSave(),
              decoration: InputDecoration(
                labelText: 'API Secret',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureXunfeiSecret ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () => setState(() => _obscureXunfeiSecret = !_obscureXunfeiSecret),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchCard() {
    final theme = Theme.of(context);
    final statusColor = _searchEngine == SearchEngine.duckduckgo
        ? Colors.orange
        : _searchApiKeyController.text.isNotEmpty
            ? Colors.green
            : Colors.grey;
    final statusText = switch (_searchEngine) {
      SearchEngine.duckduckgo => '免费，需翻墙',
      SearchEngine.bing => _searchApiKeyController.text.isNotEmpty
          ? 'Bing 已就绪'
          : '待配置',
      SearchEngine.yandex => _searchApiKeyController.text.isNotEmpty
          ? 'Yandex 已就绪'
          : '待配置',
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.language, color: theme.colorScheme.primary),
                const SizedBox(width: 8.0),
                Text('联网搜索', style: theme.textTheme.titleMedium),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withAlpha(30),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        statusText,
                        style: TextStyle(fontSize: 12, color: statusColor),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12.0),
            DropdownButtonFormField<SearchEngine>(
              initialValue: _searchEngine,
              decoration: const InputDecoration(
                labelText: '搜索引擎',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: SearchEngine.duckduckgo,
                  child: Text('DuckDuckGo（免费）'),
                ),
                DropdownMenuItem(
                  value: SearchEngine.bing,
                  child: Text('Bing'),
                ),
                DropdownMenuItem(
                  value: SearchEngine.yandex,
                  child: Text('Yandex'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _searchEngine = value);
                  _scheduleAutoSave();
                }
              },
            ),
            if (_searchEngine != SearchEngine.duckduckgo) ...[
              const SizedBox(height: 12.0),
              TextField(
                controller: _searchApiKeyController,
                onChanged: (_) => _scheduleAutoSave(),
                decoration: const InputDecoration(
                  labelText: 'API Key',
                  border: OutlineInputBorder(),
                  hintText: '请输入搜索服务 API Key',
                ),
              ),
            ],
            const SizedBox(height: 12.0),
            Text(
              _searchEngine == SearchEngine.duckduckgo
                  ? '已启用 DuckDuckGo 免费搜索引擎（需翻墙）'
                  : '请配置对应搜索引擎的 API Key',
              style: TextStyle(color: theme.colorScheme.outline, fontSize: 13.0),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTtsCard() {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.volume_up, color: theme.colorScheme.primary),
                const SizedBox(width: 8.0),
                Text('语音合成配置 (TTS)', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 8.0),
            Consumer<SettingsProvider>(
              builder: (context, settingsProvider, _) {
                return SwitchListTile(
                  title: const Text('自动朗读 AI 回复'),
                  value: settingsProvider.settings.ttsEnabled,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (value) {
                    settingsProvider.updateSettings(
                      settingsProvider.settings.copyWith(ttsEnabled: value),
                    );
                  },
                );
              },
            ),
            ListTile(
              title: const Text('语速'),
              subtitle: Slider(
                value: _ttsSpeed,
                min: 0.5,
                max: 2.0,
                divisions: 15,
                label: _ttsSpeed.toStringAsFixed(2),
                onChanged: (value) {
                  setState(() => _ttsSpeed = value);
                  _scheduleAutoSave();
                },
              ),
              trailing: SizedBox(
                width: 40,
                child: Text(
                  '${_ttsSpeed.toStringAsFixed(1)}x',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAboutCard() {
    return Card(
      child: ListTile(
        leading: Icon(Icons.info_outline, color: Theme.of(context).colorScheme.primary),
        title: const Text('关于 VoiceChat'),
        subtitle: const Text('v0.1.0'),
      ),
    );
  }
}