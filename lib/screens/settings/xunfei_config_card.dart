import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';
import 'status_badge.dart';

/// 讯飞语音识别配置卡片
class XunfeiConfigCard extends StatefulWidget {
  final TextEditingController appIdController;
  final TextEditingController apiKeyController;
  final TextEditingController apiSecretController;
  final bool obscureApiKey;
  final bool obscureApiSecret;
  final VoidCallback onToggleObscureKey;
  final VoidCallback onToggleObscureSecret;
  final VoidCallback onScheduleSave;

  const XunfeiConfigCard({
    super.key,
    required this.appIdController,
    required this.apiKeyController,
    required this.apiSecretController,
    required this.obscureApiKey,
    required this.obscureApiSecret,
    required this.onToggleObscureKey,
    required this.onToggleObscureSecret,
    required this.onScheduleSave,
  });

  @override
  State<XunfeiConfigCard> createState() => _XunfeiConfigCardState();
}

class _XunfeiConfigCardState extends State<XunfeiConfigCard> {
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
                    return StatusBadge(
                      isReady: hasCredentials,
                      readyText: '已就绪',
                      pendingText: '待配置',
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
              controller: widget.appIdController,
              onChanged: (_) => widget.onScheduleSave(),
              decoration: const InputDecoration(
                labelText: 'App ID',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12.0),
            TextField(
              controller: widget.apiKeyController,
              obscureText: widget.obscureApiKey,
              onChanged: (_) => widget.onScheduleSave(),
              decoration: InputDecoration(
                labelText: 'API Key',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(
                    widget.obscureApiKey ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: widget.onToggleObscureKey,
                ),
              ),
            ),
            const SizedBox(height: 12.0),
            TextField(
              controller: widget.apiSecretController,
              obscureText: widget.obscureApiSecret,
              onChanged: (_) => widget.onScheduleSave(),
              decoration: InputDecoration(
                labelText: 'API Secret',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(
                    widget.obscureApiSecret ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: widget.onToggleObscureSecret,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
