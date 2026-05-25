import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';
import '../../utils/auto_save_mixin.dart';
import '../settings/deepseek_config_card.dart';

class SettingsLlmScreen extends StatefulWidget {
  const SettingsLlmScreen({super.key});

  @override
  State<SettingsLlmScreen> createState() => _SettingsLlmScreenState();
}

class _SettingsLlmScreenState extends State<SettingsLlmScreen>
    with AutoSaveMixin<SettingsLlmScreen> {
  late TextEditingController _apiKeyController;
  late String _model;
  bool _obscureApiKey = true;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>().settings;
    _apiKeyController = TextEditingController(text: settings.deepseekApiKey);
    _model = settings.model;
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  @override
  Future<void> doSave() async {
    final settingsProvider = context.read<SettingsProvider>();
    await settingsProvider.updateSettings(
      settingsProvider.settings.copyWith(
        deepseekApiKey: _apiKeyController.text.trim(),
        model: _model,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('大模型配置')),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          DeepseekConfigCard(
            apiKeyController: _apiKeyController,
            obscureApiKey: _obscureApiKey,
            onToggleObscure: () =>
                setState(() => _obscureApiKey = !_obscureApiKey),
            onScheduleSave: () => scheduleAutoSave(),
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
                        scheduleAutoSave();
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
                        scheduleAutoSave();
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
