import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/voice_chat_service_provider.dart';

/// 蓝牙录音状态栏
/// 当蓝牙录音时显示绿色状态栏
class BluetoothRecordingBanner extends StatelessWidget {
  const BluetoothRecordingBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<VoiceChatServiceProvider>(
      builder: (context, service, _) {
        if (service.isBluetoothRecording) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              vertical: 6,
              horizontal: 16,
            ),
            color: Colors.green.shade100,
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Colors.green,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '蓝牙录音中...',
                  style: TextStyle(
                    color: Colors.green.shade800,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}
