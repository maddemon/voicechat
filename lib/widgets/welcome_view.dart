import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../domain/models/project.dart';
import '../providers/chat_provider.dart';
import '../providers/navigation_stack_provider.dart';
import '../providers/project_provider.dart';
import '../utils/dialogs.dart';
import 'action_card.dart';
import 'recent_chat_list.dart';

class WelcomeView extends StatelessWidget {
  final VoidCallback onNewChat;
  final VoidCallback onChatSelected;

  const WelcomeView({
    super.key,
    required this.onNewChat,
    required this.onChatSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final projectProvider = context.watch<ProjectProvider>();
    final chatProvider = context.watch<ChatProvider>();
    final recentProjects =
        List<Project>.from(projectProvider.projects.where((p) => !p.isDefault))
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final recentProjectsLimited = recentProjects.length > 3
        ? recentProjects.sublist(0, 3)
        : recentProjects;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('开始',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              )),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ActionCard(
                  icon: Icons.chat_bubble_outline,
                  title: '新对话',
                  onTap: onNewChat,
                  vertical: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ActionCard(
                  icon: Icons.folder_open,
                  title: '新主题',
                  onTap: () => showCreateProjectDialog(context),
                  vertical: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ActionCard(
                  icon: Icons.settings,
                  title: '设置',
                  onTap: () {
                    context
                        .read<NavigationStackProvider>()
                        .navigate('/settings');
                    context.go('/settings');
                  },
                  vertical: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (recentProjectsLimited.isNotEmpty) ...[
            Text('主题',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                )),
            const SizedBox(height: 12),
            ...recentProjectsLimited.map((project) => ListTile(
                  leading: const Icon(Icons.folder),
                  title: Text(project.name),
                  subtitle: Text('文档 ${project.documents.length}'),
                  onTap: () {
                    context.read<ProjectProvider>().setCurrentProject(project);
                    context.read<ChatProvider>().loadChats(project.id);
                    onChatSelected();
                  },
                )),
            if (recentProjects.length > 3)
              TextButton(
                onPressed: () {
                  context
                      .read<NavigationStackProvider>()
                      .navigate('/projects');
                  context.go('/projects');
                },
                child: Text('查看全部 (${recentProjects.length})'),
              ),
            const SizedBox(height: 16),
          ],
          Text('最近',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              )),
          const SizedBox(height: 12),
          RecentChatList(onChatTap: (chatId) async {
            final chatProvider = context.read<ChatProvider>();
            final chat = await chatProvider.getChat(chatId);
            if (chat != null && context.mounted) {
              if (chat.projectId != null) {
                final projectProvider = context.read<ProjectProvider>();
                final project = projectProvider.projects
                    .where((p) => p.id == chat.projectId)
                    .firstOrNull;
                if (project != null) {
                  projectProvider.setCurrentProject(project);
                  chatProvider.loadChats(project.id);
                }
              }
              await chatProvider.switchChat(chat);
              onChatSelected();
            }
          }),
          if (chatProvider.chats.length > 3)
            TextButton(
              onPressed: () {
                context
                    .read<NavigationStackProvider>()
                    .navigate('/chats');
                context.go('/chats');
              },
              child: Text('查看全部 (${chatProvider.chats.length})'),
            ),
        ],
      ),
    );
  }
}
