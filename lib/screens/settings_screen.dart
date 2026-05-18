import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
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
  bool _isSaving = false;
  double _ttsSpeed = 0.5;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>().settings;
    _apiKeyController = TextEditingController(text: settings.deepseekApiKey);
    _xunfeiAppIdController = TextEditingController(text: settings.xunfeiAppId);
    _xunfeiApiKeyController = TextEditingController(text: settings.xunfeiApiKey);
    _xunfeiApiSecretController = TextEditingController(text: settings.xunfeiApiSecret);
    _ttsSpeed = settings.ttsSpeed;
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _xunfeiAppIdController.dispose();
    _xunfeiApiKeyController.dispose();
    _xunfeiApiSecretController.dispose();
    super.dispose();
  }

  Future<void> _saveAll() async {
    setState(() => _isSaving = true);
    try {
      final settingsProvider = context.read<SettingsProvider>();
      final ttsProvider = context.read<TtsProvider>();
      await settingsProvider.updateSettings(
        settingsProvider.settings.copyWith(
          deepseekApiKey: _apiKeyController.text.trim(),
          xunfeiAppId: _xunfeiAppIdController.text.trim(),
          xunfeiApiKey: _xunfeiApiKeyController.text.trim(),
          xunfeiApiSecret: _xunfeiApiSecretController.text.trim(),
          ttsSpeed: _ttsSpeed,
        ),
      );
      if (_ttsSpeed != settingsProvider.settings.ttsSpeed) {
        await ttsProvider.setSpeed(_ttsSpeed);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('设置已保存')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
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
              _buildTtsCard(),
              const SizedBox(height: 16.0),
              _buildAboutCard(),
              const SizedBox(height: 16.0),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _isSaving ? null : _saveAll,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 16.0,
                          height: 16.0,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.0,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save),
                  label: Text(_isSaving ? '保存中...' : '保存全部设置'),
                ),
              ),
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
              decoration: const InputDecoration(
                labelText: 'App ID',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12.0),
            TextField(
              controller: _xunfeiApiKeyController,
              obscureText: _obscureXunfeiKey,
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
                min: 0.25,
                max: 0.75,
                divisions: 10,
                label: _ttsSpeed.toStringAsFixed(2),
                onChanged: (value) {
                  setState(() => _ttsSpeed = value);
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