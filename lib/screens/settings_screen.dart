import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'settings/settings_feedback_sheet.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          _buildSection(
            context,
            title: 'AI 与交互',
            items: [
              _SettingsItem(
                icon: Icons.auto_awesome,
                iconColor: theme.colorScheme.primary,
                title: '大模型配置',
                subtitle: 'DeepSeek API Key、模型选择、深度思考',
                onTap: () => context.push('/settings/llm'),
              ),
              _SettingsItem(
                icon: Icons.record_voice_over,
                iconColor: theme.colorScheme.primary,
                title: '语音交互',
                subtitle: 'ASR、TTS、打断延迟、音频检测',
                onTap: () => context.push('/settings/voice'),
              ),
              _SettingsItem(
                icon: Icons.search,
                iconColor: theme.colorScheme.primary,
                title: '搜索与嵌入',
                subtitle: '搜索引擎、Embedding 配置',
                onTap: () => context.push('/settings/search'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildSection(
            context,
            title: '数据管理',
            items: [
              _SettingsItem(
                icon: Icons.star,
                iconColor: Colors.amber,
                title: '收藏夹',
                subtitle: '查看和管理收藏的 LLM 回复',
                onTap: () => context.push('/settings/favorites'),
              ),
              _SettingsItem(
                icon: Icons.psychology,
                iconColor: theme.colorScheme.primary,
                title: '长期记忆',
                subtitle: '管理 AI 的长期记忆',
                onTap: () => context.push('/settings/memory'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildSection(
            context,
            title: '应用',
            items: [
              _SettingsItem(
                icon: Icons.feedback,
                iconColor: theme.colorScheme.primary,
                title: '意见反馈',
                subtitle: '告诉我们你的想法',
                onTap: () => _showFeedbackSheet(context),
              ),
              _SettingsItem(
                icon: Icons.shield,
                iconColor: theme.colorScheme.primary,
                title: '隐私与权限',
                subtitle: '麦克风权限、通知权限',
                onTap: () => context.push('/settings/privacy'),
              ),
              _SettingsItem(
                icon: Icons.info,
                iconColor: theme.colorScheme.primary,
                title: '关于',
                subtitle: '版本号、用户协议、隐私政策',
                onTap: () => context.push('/settings/about'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required String title,
    required List<_SettingsItem> items,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ...items.map((item) => _buildListItem(context, item)),
        ],
      ),
    );
  }

  Widget _buildListItem(BuildContext context, _SettingsItem item) {
    return ListTile(
      leading: Icon(item.icon, color: item.iconColor),
      title: Text(item.title),
      subtitle: item.subtitle != null
          ? Text(item.subtitle!, style: const TextStyle(fontSize: 13))
          : null,
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: item.onTap,
    );
  }

  void _showFeedbackSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => const SettingsFeedbackSheet(),
    );
  }
}

class _SettingsItem {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _SettingsItem({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    required this.onTap,
  });
}
