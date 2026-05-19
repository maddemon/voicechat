import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';

/// TTS 语音合成配置卡片
class TtsConfigCard extends StatefulWidget {
  final double ttsSpeed;
  final ValueChanged<double> onTtsSpeedChanged;
  final VoidCallback onScheduleSave;

  const TtsConfigCard({
    super.key,
    required this.ttsSpeed,
    required this.onTtsSpeedChanged,
    required this.onScheduleSave,
  });

  @override
  State<TtsConfigCard> createState() => _TtsConfigCardState();
}

class _TtsConfigCardState extends State<TtsConfigCard> {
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
                value: widget.ttsSpeed,
                min: 0.5,
                max: 2.0,
                divisions: 15,
                label: widget.ttsSpeed.toStringAsFixed(2),
                onChanged: (value) {
                  widget.onTtsSpeedChanged(value);
                  widget.onScheduleSave();
                },
              ),
              trailing: SizedBox(
                width: 40,
                child: Text(
                  '${widget.ttsSpeed.toStringAsFixed(1)}x',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
