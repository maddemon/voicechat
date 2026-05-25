import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class SettingsAboutScreen extends StatelessWidget {
  const SettingsAboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('关于')),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  Icon(Icons.chat, size: 48, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text('VoiceChat', style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 4),
                  Text(
                    'v0.1.0',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'AI 语音聊天应用',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.description_outlined,
                      color: theme.colorScheme.primary),
                  title: const Text('用户协议'),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => context.push('/settings/about/user-agreement'),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  leading: Icon(Icons.shield_outlined,
                      color: theme.colorScheme.primary),
                  title: const Text('隐私政策'),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => context.push('/settings/about/privacy-policy'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
