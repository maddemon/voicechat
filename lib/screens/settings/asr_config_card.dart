import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/voice_chat_orchestrator.dart';
import '../../providers/settings_provider.dart';

class AsrConfigCard extends StatelessWidget {
  final VoidCallback onScheduleSave;

  const AsrConfigCard({super.key, required this.onScheduleSave});

  @override
  Widget build(BuildContext context) {
    final orchestrator = context.watch<VoiceChatOrchestrator>();
    final settingsProvider = context.watch<SettingsProvider>();
    final currentLanguage = settingsProvider.settings.asrLanguageCode;
    final multiLangEnabled = settingsProvider.settings.asrMultiLangEnabled;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '语音识别 (ASR)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'SenseVoice 离线识别 (sherpa_onnx)',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),
            _buildModelStatus(orchestrator),
            const SizedBox(height: 16),
            _buildLanguageSelector(context, currentLanguage, settingsProvider),
            const SizedBox(height: 12),
            _buildMultiLangSwitch(context, multiLangEnabled, settingsProvider),
          ],
        ),
      ),
    );
  }

  Widget _buildLanguageSelector(
    BuildContext context,
    String currentLanguage,
    SettingsProvider settingsProvider,
  ) {
    final languageOptions = const {
      'zh': '中文',
      'en': '英文',
      'ja': '日语',
      'ko': '韩语',
      'fr': '法语',
      'de': '德语',
      'es': '西班牙语',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '识别语言',
          style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
        ),
        const SizedBox(height: 4),
        DropdownButtonFormField<String>(
          value: languageOptions.containsKey(currentLanguage)
              ? currentLanguage
              : 'zh',
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
          ),
          items: languageOptions.entries.map((entry) {
            return DropdownMenuItem(
              value: entry.key,
              child: Text(entry.value),
            );
          }).toList(),
          onChanged: (value) async {
            if (value != null) {
              await settingsProvider.updateAsrLanguage(value);
              onScheduleSave();
            }
          },
        ),
      ],
    );
  }

  Widget _buildMultiLangSwitch(
    BuildContext context,
    bool enabled,
    SettingsProvider settingsProvider,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '多语言识别',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              '同时支持中文、英文、日语、韩语、粤语',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ),
        Switch(
          value: enabled,
          onChanged: (value) async {
            await settingsProvider.updateMultiLangEnabled(value);
            onScheduleSave();
          },
        ),
      ],
    );
  }

  Widget _buildModelStatus(VoiceChatOrchestrator orchestrator) {
    if (orchestrator.isDownloading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            orchestrator.downloadStatus,
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: orchestrator.downloadProgress),
        ],
      );
    }

    if (orchestrator.modelsReady) {
      return Row(
        children: [
          Icon(Icons.check_circle, color: Colors.green.shade600, size: 16),
          const SizedBox(width: 4),
          Text(
            '模型已就绪',
            style: TextStyle(fontSize: 13, color: Colors.green.shade700),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.warning_amber, color: Colors.orange.shade600, size: 16),
            const SizedBox(width: 4),
            Text(
              '模型未解压到本地',
              style: TextStyle(fontSize: 13, color: Colors.orange.shade700),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => orchestrator.ensureModelsReady(),
            icon: const Icon(Icons.unarchive, size: 18),
            label: const Text('解压模型'),
          ),
        ),
      ],
    );
  }
}
