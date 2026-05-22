import 'package:flutter/material.dart';

import '../../domain/models/settings.dart';
import '../../injection.dart';
import '../../providers/settings_provider.dart';
import '../../services/embedding_service.dart';
import '../../services/memory_service.dart';
import 'status_badge.dart';

class EmbeddingConfigCard extends StatefulWidget {
  final EmbeddingProvider provider;
  final TextEditingController apiKeyController;
  final TextEditingController baseUrlController;
  final TextEditingController modelController;
  final ValueChanged<EmbeddingProvider> onProviderChanged;
  final VoidCallback onScheduleSave;

  const EmbeddingConfigCard({
    super.key,
    required this.provider,
    required this.apiKeyController,
    required this.baseUrlController,
    required this.modelController,
    required this.onProviderChanged,
    required this.onScheduleSave,
  });

  @override
  State<EmbeddingConfigCard> createState() => _EmbeddingConfigCardState();
}

class _EmbeddingConfigCardState extends State<EmbeddingConfigCard> {
  bool _testing = false;
  bool? _testResult;
  bool _rebuilding = false;
  double _rebuildProgress = 0;
  int _rebuildTotal = 0;
  int _rebuildDone = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isConfigured = widget.apiKeyController.text.isNotEmpty;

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
                Text('向量检索', style: theme.textTheme.titleMedium),
                const Spacer(),
                StatusBadge(
                  isReady: isConfigured,
                  readyText: '已配置',
                  pendingText: '未配置',
                ),
              ],
            ),
            const SizedBox(height: 12.0),
            DropdownButtonFormField<EmbeddingProvider>(
              value: widget.provider,
              decoration: const InputDecoration(
                labelText: 'Embedding 提供商',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: EmbeddingProvider.openai,
                  child: Text('OpenAI'),
                ),
                DropdownMenuItem(
                  value: EmbeddingProvider.deepseek,
                  child: Text('DeepSeek'),
                ),
                DropdownMenuItem(
                  value: EmbeddingProvider.siliconflow,
                  child: Text('SiliconFlow'),
                ),
                DropdownMenuItem(
                  value: EmbeddingProvider.zhipu,
                  child: Text('智谱'),
                ),
                DropdownMenuItem(
                  value: EmbeddingProvider.tongyi,
                  child: Text('通义'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  widget.onProviderChanged(value);
                  widget.onScheduleSave();
                }
              },
            ),
            const SizedBox(height: 12.0),
            TextField(
              controller: widget.apiKeyController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'API Key',
                border: OutlineInputBorder(),
                hintText: '请输入 Embedding API Key',
              ),
              onChanged: (_) => widget.onScheduleSave(),
            ),
            const SizedBox(height: 12.0),
            TextField(
              controller: widget.baseUrlController,
              decoration: const InputDecoration(
                labelText: 'Base URL',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => widget.onScheduleSave(),
            ),
            const SizedBox(height: 12.0),
            TextField(
              controller: widget.modelController,
              decoration: const InputDecoration(
                labelText: '模型',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => widget.onScheduleSave(),
            ),
            const SizedBox(height: 12.0),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: _testing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_find, size: 18),
                    label: Text(_testing ? '测试中...' : '测试连接'),
                    onPressed: _testing ? null : _testConnection,
                  ),
                ),
                if (isConfigured) ...[
                  const SizedBox(width: 8.0),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: _rebuilding
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_fix_high, size: 18),
                      label: Text(
                        _rebuilding ? '$_rebuildDone/$_rebuildTotal' : '补算向量',
                      ),
                      onPressed: _rebuilding ? null : _rebuildEmbeddings,
                    ),
                  ),
                ],
              ],
            ),
            if (_testResult != null) ...[
              const SizedBox(height: 8.0),
              Text(
                _testResult! ? '连接成功' : '连接失败',
                style: TextStyle(
                  color: _testResult! ? Colors.green : Colors.red,
                  fontSize: 13.0,
                ),
              ),
            ],
            if (_rebuilding) ...[
              const SizedBox(height: 8.0),
              LinearProgressIndicator(value: _rebuildProgress),
            ],
            const SizedBox(height: 12.0),
            Text(
              isConfigured ? '记忆搜索将使用向量语义检索，体验更智能' : '配置后记忆搜索升级为向量语义检索',
              style:
                  TextStyle(color: theme.colorScheme.outline, fontSize: 13.0),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      final settings = getIt<SettingsProvider>().settings;
      final service = EmbeddingService(
        baseUrl: settings.embeddingBaseUrl,
        apiKey: settings.embeddingApiKey,
        model: settings.embeddingModel,
        endpoint: settings.embeddingEndpoint,
      );
      final ok = await service.testConnection();
      if (mounted) setState(() => _testResult = ok);
    } catch (_) {
      if (mounted) setState(() => _testResult = false);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _rebuildEmbeddings() async {
    setState(() {
      _rebuilding = true;
      _rebuildProgress = 0;
      _rebuildDone = 0;
      _rebuildTotal = 0;
    });
    try {
      final memoryService = getIt<MemoryService>();
      await for (final progress in memoryService.rebuildAllEmbeddings()) {
        if (!mounted) return;
        setState(() {
          _rebuildDone = progress.$1;
          _rebuildTotal = progress.$2;
          _rebuildProgress =
              _rebuildTotal > 0 ? _rebuildDone / _rebuildTotal : 0;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _rebuilding = false);
    }
  }
}
