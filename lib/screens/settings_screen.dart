import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../app_scaffold.dart';
import '../domain/models/settings.dart';
import '../providers/settings_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _apiKeyController;
  bool _obscureApiKey = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>();
    _apiKeyController = TextEditingController(text: settings.apiKey);
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _saveApiKey() async {
    setState(() => _isSaving = true);
    try {
      await context.read<SettingsProvider>().setApiKey(_apiKeyController.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('API Key 已保存')),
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          context.go('/chat');
        }
      },
      child: Column(
        children: [
          AppBar(
            leading: IconButton(
              icon: const Icon(Icons.menu),
              onPressed: () => scaffoldKey.currentState?.openDrawer(),
            ),
            title: const Text('设置'),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16.0),
              children: [
                // API Key 设置
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.key,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 8.0),
                            Text(
                              'DeepSeek API Key',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8.0),
                        Text(
                          '在 platform.deepseek.com 获取 API Key',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.outline,
                            fontSize: 13.0,
                          ),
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
                                    _obscureApiKey
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                  ),
                                  onPressed: () {
                                    setState(() => _obscureApiKey = !_obscureApiKey);
                                  },
                                ),
                                if (_apiKeyController.text.isNotEmpty)
                                  IconButton(
                                    icon: const Icon(Icons.clear),
                                    onPressed: () {
                                      _apiKeyController.clear();
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12.0),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _isSaving ? null : _saveApiKey,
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
                            label: Text(_isSaving ? '保存中...' : '保存'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16.0),

                // 模型设置
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.smart_toy,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 8.0),
                            Text(
                              '模型设置',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16.0),
                        Consumer<SettingsProvider>(
                          builder: (context, settingsProvider, _) {
                            return DropdownButtonFormField<String>(
                              value: settingsProvider.settings.model,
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
                        const SizedBox(height: 12.0),
                        Consumer<SettingsProvider>(
                          builder: (context, settingsProvider, _) {
                            return SwitchListTile(
                              title: const Text('TTS 语音播报'),
                              subtitle: const Text('AI 回复自动朗读'),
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
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16.0),

                // 关于
                Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.info_outline,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: const Text('关于 VoiceChat'),
                    subtitle: const Text('v0.1.0'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}