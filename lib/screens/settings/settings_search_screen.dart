import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/models/settings.dart';
import '../../providers/chat_provider.dart';
import '../../providers/settings_provider.dart';
import '../../utils/auto_save_mixin.dart';
import '../settings/embedding_config_card.dart';
import '../settings/search_config_card.dart';

class SettingsSearchScreen extends StatefulWidget {
  const SettingsSearchScreen({super.key});

  @override
  State<SettingsSearchScreen> createState() => _SettingsSearchScreenState();
}

class _SettingsSearchScreenState extends State<SettingsSearchScreen>
    with AutoSaveMixin<SettingsSearchScreen> {
  final _searchApiKeyController = TextEditingController();
  final _embeddingApiKeyController = TextEditingController();
  final _embeddingBaseUrlController = TextEditingController();
  final _embeddingModelController = TextEditingController();
  late SearchEngine _searchEngine;
  late EmbeddingProvider _embeddingProvider;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>().settings;
    _searchApiKeyController.text = settings.searchApiKey;
    _searchEngine = settings.searchEngine;
    _embeddingApiKeyController.text = settings.embeddingApiKey;
    _embeddingBaseUrlController.text = settings.embeddingBaseUrl;
    _embeddingModelController.text = settings.embeddingModel;
    _embeddingProvider = _inferEmbeddingProvider(settings.embeddingBaseUrl);
  }

  @override
  void dispose() {
    _searchApiKeyController.dispose();
    _embeddingApiKeyController.dispose();
    _embeddingBaseUrlController.dispose();
    _embeddingModelController.dispose();
    super.dispose();
  }

  @override
  Future<void> doSave() async {
    final settingsProvider = context.read<SettingsProvider>();
    final chatProvider = context.read<ChatProvider>();
    await settingsProvider.updateSettings(
      settingsProvider.settings.copyWith(
        searchEngine: _searchEngine,
        searchApiKey: _searchApiKeyController.text.trim(),
        embeddingBaseUrl: _embeddingBaseUrlController.text.trim(),
        embeddingApiKey: _embeddingApiKeyController.text.trim(),
        embeddingModel: _embeddingModelController.text.trim(),
        embeddingEndpoint: _embeddingProvider.defaultEndpoint,
      ),
    );
    chatProvider.updateSearchConfig(
      settingsProvider.settings.copyWith(
        searchEngine: _searchEngine,
        searchApiKey: _searchApiKeyController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('搜索与嵌入')),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          SearchConfigCard(
            searchEngine: _searchEngine,
            apiKeyController: _searchApiKeyController,
            onSearchEngineChanged: (value) =>
                setState(() => _searchEngine = value),
            onScheduleSave: () => scheduleAutoSave(),
          ),
          const SizedBox(height: 16),
          EmbeddingConfigCard(
            provider: _embeddingProvider,
            apiKeyController: _embeddingApiKeyController,
            baseUrlController: _embeddingBaseUrlController,
            modelController: _embeddingModelController,
            onProviderChanged: (value) {
              setState(() {
                _embeddingProvider = value;
                _embeddingBaseUrlController.text = value.defaultBaseUrl;
                _embeddingModelController.text = value.defaultModel;
              });
            },
            onScheduleSave: () => scheduleAutoSave(),
          ),
        ],
      ),
    );
  }

  static EmbeddingProvider _inferEmbeddingProvider(String baseUrl) {
    for (final p in EmbeddingProvider.values) {
      if (baseUrl.contains(p.defaultBaseUrl.replaceAll('https://', ''))) {
        return p;
      }
    }
    return EmbeddingProvider.openai;
  }
}
