import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../domain/models/project.dart';
import '../providers/chat_provider.dart';
import '../providers/project_provider.dart';

class ProjectHomeView extends StatelessWidget {
  final Project project;
  final VoidCallback onNewChat;
  final VoidCallback onChatSelected;

  const ProjectHomeView({
    super.key,
    required this.project,
    required this.onNewChat,
    required this.onChatSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chatProvider = context.watch<ChatProvider>();
    final projectProvider = context.watch<ProjectProvider>();
    final currentProject = projectProvider.projects.firstWhere(
      (p) => p.id == project.id,
      orElse: () => project,
    );
    final projectChats = chatProvider.chats;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.folder, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                project.name,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            project.systemPrompt.isNotEmpty
                ? '提示词: ${project.systemPrompt}'
                : '暂无自定义提示词',
            style: TextStyle(
              color: theme.colorScheme.outline,
              fontSize: 13,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 20),

          _ActionCard(
            icon: Icons.chat_bubble_outline,
            title: '新对话',
            subtitle: '在此主题下开始新对话',
            onTap: onNewChat,
          ),

          const SizedBox(height: 24),

          Text('对话记录', style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          )),
          const SizedBox(height: 8),

          if (projectChats.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  '暂无对话记录',
                  style: TextStyle(color: theme.colorScheme.outline),
                ),
              ),
            )
          else
            ...projectChats.map((chat) => ListTile(
                  leading: const Icon(Icons.chat),
                  title: Text(chat.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    _formatTime(chat.updatedAt),
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                  dense: true,
                  onTap: () async {
                    await chatProvider.switchChat(chat);
                    onChatSelected();
                  },
                )),

          const SizedBox(height: 24),

          Text('设置', style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          )),
          const SizedBox(height: 8),

          Card(
            child: ListTile(
              leading: const Icon(Icons.psychology),
              title: const Text('全局提示词'),
              subtitle: Text(
                currentProject.systemPrompt.isNotEmpty
                    ? currentProject.systemPrompt
                    : '点击编辑',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showEditPromptDialog(context, currentProject),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.description),
              title: const Text('文档'),
              subtitle: Text(
                currentProject.documents.isNotEmpty
                    ? '${currentProject.documents.length} 个文档'
                    : '点击上传',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showDocumentsDialog(context, currentProject),
            ),
          ),
        ],
      ),
    );
  }

  static String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    if (diff.inDays < 7) return '${diff.inDays} 天前';
    return '${time.month}/${time.day}';
  }

  void _showEditPromptDialog(BuildContext context, Project project) {
    final controller = TextEditingController(text: project.systemPrompt);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑全局提示词'),
        content: TextField(
          controller: controller,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: '例如：你是一个英语口语教练...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              await context.read<ProjectProvider>().updateProject(
                id: project.id,
                systemPrompt: controller.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  void _showDocumentsDialog(BuildContext context, Project project) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('文档管理'),
        content: SizedBox(
          width: double.maxFinite,
          child: project.documents.isEmpty
              ? const Text('暂无文档')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: project.documents.length,
                  itemBuilder: (context, index) {
                    final doc = project.documents[index];
                    final name = doc.split('\\').last.split('/').last;
                    return ListTile(
                      title: Text(name),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () {
                          context.read<ProjectProvider>().removeDocument(
                            project.id, doc,
                          );
                        },
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Icon(icon, color: theme.colorScheme.primary),
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}