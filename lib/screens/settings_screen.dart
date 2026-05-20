import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../domain/models/settings.dart';
import '../providers/chat_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/tts_provider.dart';
import 'settings/deepseek_config_card.dart';
import 'settings/xunfei_config_card.dart';
import 'settings/asr_config_card.dart';
import 'settings/search_config_card.dart';
import 'settings/tts_config_card.dart';
import 'settings/about_card.dart';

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
              DeepseekConfigCard(
                apiKeyController: _apiKeyController,
                obscureApiKey: _obscureApiKey,
                onToggleObscure: () => setState(() => _obscureApiKey = !_obscureApiKey),
                onScheduleSave: _scheduleAutoSave,
              ),
              const SizedBox(height: 16.0),
              AsrConfigCard(onScheduleSave: _scheduleAutoSave),
              const SizedBox(height: 16.0),
              XunfeiConfigCard(
                appIdController: _xunfeiAppIdController,
                apiKeyController: _xunfeiApiKeyController,
                apiSecretController: _xunfeiApiSecretController,
                obscureApiKey: _obscureXunfeiKey,
                obscureApiSecret: _obscureXunfeiSecret,
                onToggleObscureKey: () => setState(() => _obscureXunfeiKey = !_obscureXunfeiKey),
                onToggleObscureSecret: () => setState(() => _obscureXunfeiSecret = !_obscureXunfeiSecret),
                onScheduleSave: _scheduleAutoSave,
              ),
              const SizedBox(height: 16.0),
              SearchConfigCard(
                searchEngine: _searchEngine,
                apiKeyController: _searchApiKeyController,
                onSearchEngineChanged: (value) => setState(() => _searchEngine = value),
                onScheduleSave: _scheduleAutoSave,
              ),
              const SizedBox(height: 16.0),
              TtsConfigCard(
                ttsSpeed: _ttsSpeed,
                onTtsSpeedChanged: (value) => setState(() => _ttsSpeed = value),
                onScheduleSave: _scheduleAutoSave,
              ),
              const SizedBox(height: 16.0),
              const AboutCard(),
            ],
          ),
        ),
      ],
    );
  }
}