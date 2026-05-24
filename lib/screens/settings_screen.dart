import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../domain/models/settings.dart';
import '../injection.dart';
import '../providers/chat_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/tts_provider.dart';
import '../services/memory_service.dart';
import '../widgets/slider_config_card.dart';
import 'favorites_screen.dart';
import 'memory_list_screen.dart';
import 'settings/about_card.dart';
import 'settings/asr_config_card.dart';
import 'settings/deepseek_config_card.dart';
import 'settings/embedding_config_card.dart';
import 'settings/search_config_card.dart';
import 'settings/tts_config_card.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _apiKeyController;
  bool _obscureApiKey = true;
  double _ttsSpeed = 1.0;
  double _vadMinSilenceDuration = 3.0;
  int _interruptDelayMs = 1000;
  double _audioDetectionThreshold = 0.5;
  int _maxRecordingDurationMs = 60000;
  final _searchApiKeyController = TextEditingController();
  final _embeddingApiKeyController = TextEditingController();
  final _embeddingBaseUrlController = TextEditingController();
  final _embeddingModelController = TextEditingController();
  late SearchEngine _searchEngine;
  late EmbeddingProvider _embeddingProvider;
  Timer? _saveDebounce;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>().settings;
    _apiKeyController = TextEditingController(text: settings.deepseekApiKey);
    _ttsSpeed = settings.ttsSpeed;
    _vadMinSilenceDuration = settings.vadMinSilenceDuration;
    _interruptDelayMs = settings.interruptDelayMs;
    _audioDetectionThreshold = settings.audioDetectionThreshold;
    _maxRecordingDurationMs = settings.maxRecordingDurationMs;
    _searchApiKeyController.text = settings.searchApiKey;
    _searchEngine = settings.searchEngine;
    _embeddingApiKeyController.text = settings.embeddingApiKey;
    _embeddingBaseUrlController.text = settings.embeddingBaseUrl;
    _embeddingModelController.text = settings.embeddingModel;
    _embeddingProvider = _inferEmbeddingProvider(settings.embeddingBaseUrl);
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _apiKeyController.dispose();
    _searchApiKeyController.dispose();
    _embeddingApiKeyController.dispose();
    _embeddingBaseUrlController.dispose();
    _embeddingModelController.dispose();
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
      final previousSpeed = settingsProvider.settings.ttsSpeed;
      await settingsProvider.updateSettings(
        settingsProvider.settings.copyWith(
          deepseekApiKey: _apiKeyController.text.trim(),
          ttsSpeed: _ttsSpeed,
          vadMinSilenceDuration: _vadMinSilenceDuration,
          searchEngine: _searchEngine,
          searchApiKey: _searchApiKeyController.text.trim(),
          interruptDelayMs: _interruptDelayMs,
          audioDetectionThreshold: _audioDetectionThreshold,
          maxRecordingDurationMs: _maxRecordingDurationMs,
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
      if (_ttsSpeed != previousSpeed) {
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
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/chat'),
        ),
        title: const Text('设置'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          DeepseekConfigCard(
            apiKeyController: _apiKeyController,
            obscureApiKey: _obscureApiKey,
            onToggleObscure: () =>
                setState(() => _obscureApiKey = !_obscureApiKey),
            onScheduleSave: _scheduleAutoSave,
          ),
          const SizedBox(height: 16.0),
          AsrConfigCard(onScheduleSave: _scheduleAutoSave),
          const SizedBox(height: 16.0),
          _buildVadConfigCard(),
          const SizedBox(height: 16.0),
          _buildInterruptDelayCard(),
          const SizedBox(height: 16.0),
          _buildAudioDetectionCard(),
          const SizedBox(height: 16.0),
          _buildMaxRecordingDurationCard(),
          const SizedBox(height: 16.0),
          SearchConfigCard(
            searchEngine: _searchEngine,
            apiKeyController: _searchApiKeyController,
            onSearchEngineChanged: (value) =>
                setState(() => _searchEngine = value),
            onScheduleSave: _scheduleAutoSave,
          ),
          const SizedBox(height: 16.0),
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
            onScheduleSave: _scheduleAutoSave,
          ),
          const SizedBox(height: 16.0),
          TtsConfigCard(
            ttsSpeed: _ttsSpeed,
            onTtsSpeedChanged: (value) => setState(() => _ttsSpeed = value),
            onScheduleSave: _scheduleAutoSave,
          ),
          const SizedBox(height: 16.0),
          _buildMemoryManagementCard(),
          const SizedBox(height: 16.0),
          const AboutCard(),
        ],
      ),
    );
  }

  Widget _buildVadConfigCard() {
    return SliderConfigCard(
      icon: Icons.hearing,
      title: 'VAD 静音检测时长',
      description: '用户说话停顿超过此时长后结束录音，范围 3~5 秒',
      value: _vadMinSilenceDuration,
      min: 3.0,
      max: 5.0,
      divisions: 4,
      labelBuilder: (v) => '${v.toStringAsFixed(1)} 秒',
      displayValueBuilder: (v) => '${v.toStringAsFixed(1)} 秒',
      onChanged: (value) {
        setState(() => _vadMinSilenceDuration = value);
        _scheduleAutoSave();
      },
    );
  }

  Widget _buildInterruptDelayCard() {
    return SliderConfigCard(
      icon: Icons.timer,
      title: '打断延迟',
      description: '检测到用户说话后延迟开始打断的时间，范围 100~1000ms',
      value: _interruptDelayMs.toDouble(),
      min: 100,
      max: 1000,
      divisions: 9,
      labelBuilder: (v) => '${v.toInt()}ms',
      displayValueBuilder: (v) => '${v.toInt()}ms',
      onChanged: (value) {
        setState(() => _interruptDelayMs = value.toInt());
        _scheduleAutoSave();
      },
    );
  }

  Widget _buildAudioDetectionCard() {
    return SliderConfigCard(
      icon: Icons.graphic_eq,
      title: '音频检测阈值',
      description: '音频信号检测灵敏度，值越小越容易检测到声音',
      value: _audioDetectionThreshold,
      min: 0.0,
      max: 1.0,
      divisions: 10,
      labelBuilder: (v) => v.toStringAsFixed(2),
      displayValueBuilder: (v) => v.toStringAsFixed(2),
      onChanged: (value) {
        setState(() => _audioDetectionThreshold = value);
        _scheduleAutoSave();
      },
    );
  }

  Widget _buildMaxRecordingDurationCard() {
    return SliderConfigCard(
      icon: Icons.mic,
      title: '最大录音时长',
      description: '单次录音的最大持续时间，范围 10~120 秒',
      value: _maxRecordingDurationMs.toDouble(),
      min: 10000,
      max: 120000,
      divisions: 11,
      labelBuilder: (v) => '${(v.toInt() ~/ 1000)}秒',
      displayValueBuilder: (v) => '${(v.toInt() ~/ 1000)}秒',
      onChanged: (value) {
        setState(() => _maxRecordingDurationMs = value.toInt());
        _scheduleAutoSave();
      },
    );
  }

  Widget _buildMemoryManagementCard() {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.psychology, color: theme.colorScheme.primary),
                const SizedBox(width: 8.0),
                Text('记忆管理', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 8.0),
            Text(
              '管理AI的长期记忆，查看收藏和衰减过期记忆',
              style:
                  TextStyle(color: theme.colorScheme.outline, fontSize: 13.0),
            ),
            const SizedBox(height: 12.0),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.list_alt, size: 18),
                    label: const Text('全部记忆'),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const MemoryListScreen(),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8.0),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.star_outline, size: 18),
                    label: const Text('收藏夹'),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const FavoritesScreen(),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8.0),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
                label: const Text('衰减过期'),
                onPressed: () async {
                  try {
                    final memoryService = getIt<MemoryService>();
                    await memoryService.decayStaleMemories();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('已衰减30天未访问的记忆'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    }
                  } catch (_) {}
                },
              ),
            ),
          ],
        ),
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
