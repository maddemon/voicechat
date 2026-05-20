import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/voice_chat_orchestrator.dart';

class BluetoothRecordingBanner extends StatelessWidget {
  const BluetoothRecordingBanner({super.key});

  Color _bannerColor(ConversationMode mode) {
    switch (mode) {
      case ConversationMode.idle:
        return Colors.transparent;
      case ConversationMode.listening:
        return Colors.blue.shade100;
      case ConversationMode.recording:
        return Colors.green.shade100;
      case ConversationMode.processing:
        return Colors.orange.shade100;
      case ConversationMode.speaking:
        return Colors.purple.shade100;
    }
  }

  Color _dotColor(ConversationMode mode) {
    switch (mode) {
      case ConversationMode.idle:
        return Colors.transparent;
      case ConversationMode.listening:
        return Colors.blue;
      case ConversationMode.recording:
        return Colors.green;
      case ConversationMode.processing:
        return Colors.orange;
      case ConversationMode.speaking:
        return Colors.purple;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<VoiceChatOrchestrator>(
      builder: (context, orchestrator, _) {
        if (orchestrator.mode == ConversationMode.idle) {
          return const SizedBox.shrink();
        }
        final mode = orchestrator.mode;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            vertical: 6,
            horizontal: 16,
          ),
          color: _bannerColor(mode),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: _dotColor(mode),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                orchestrator.statusText,
                style: TextStyle(
                  color: _dotColor(mode).withOpacity(0.8),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
