import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';
import 'status_badge.dart';

/// DeepSeek 大模型配置卡片
class DeepseekConfigCard extends StatefulWidget {
  final TextEditingController apiKeyController;
  final bool obscureApiKey;
  final VoidCallback onToggleObscure;
  final VoidCallback onScheduleSave;

  const DeepseekConfigCard({
    super.key,
    required this.apiKeyController,
    required this.obscureApiKey,
    required this.onToggleObscure,
    required this.onScheduleSave,
  });

  @override
  State<DeepseekConfigCard> createState() => _DeepseekConfigCardState();
}

class _DeepseekConfigCardState extends State<DeepseekConfigCard> {
  @override
  Widget build(BuildContext context) {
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
                    return StatusBadge(
                      isReady: hasKey,
                      readyText: '已就绪',
                      pendingText: '待配置',
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 8.0),
            Text(
              '在 platform.deepseek.com 获取 API Key',
              style:
                  TextStyle(color: theme.colorScheme.outline, fontSize: 13.0),
            ),
            const SizedBox(height: 12.0),
            TextField(
              controller: widget.apiKeyController,
              obscureText: widget.obscureApiKey,
              onChanged: (_) => widget.onScheduleSave(),
              decoration: InputDecoration(
                hintText: 'sk-xxxxxxxxxxxxxxxx',
                border: const OutlineInputBorder(),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        widget.obscureApiKey
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: widget.onToggleObscure,
                    ),
                    if (widget.apiKeyController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => widget.apiKeyController.clear(),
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
                      value: 'deepseek-v4-pro',
                      child: Text('DeepSeek V4 Pro'),
                    ),
                    DropdownMenuItem(
                      value: 'deepseek-v4-flash',
                      child: Text('DeepSeek V4 Flash'),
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
}
