import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/voice_chat_orchestrator.dart';

class AsrConfigCard extends StatelessWidget {
  final VoidCallback onScheduleSave;

  const AsrConfigCard({super.key, required this.onScheduleSave});

  @override
  Widget build(BuildContext context) {
    final orchestrator = context.watch<VoiceChatOrchestrator>();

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
          ],
        ),
      ),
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
