import 'package:flutter/material.dart';

/// 关于信息卡片
class AboutCard extends StatelessWidget {
  const AboutCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(Icons.info_outline,
            color: Theme.of(context).colorScheme.primary),
        title: const Text('关于 VoiceChat'),
        subtitle: const Text('v0.1.0'),
      ),
    );
  }
}
