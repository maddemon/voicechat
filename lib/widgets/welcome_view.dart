import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../domain/models/project.dart';
import '../providers/chat_provider.dart';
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
    final recentProjects = List<Project>.from(projectProvider.projects)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final recentProjectsLimited = recentProjects.length > 3
        ? recentProjects.sublist(0, 3)
        : recentProjects;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('开始', style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          )),
          const SizedBox(height: 12),
          ActionCard(
            icon: Icons.chat_bubble_outline,
            title: '新对话',
            subtitle: '开始一个新的对话',
            onTap: onNewChat,
          ),
          ActionCard(
            icon: Icons.folder_open,
            title: '新主题',
            subtitle: '创建一个定制主题',
            onTap: () => showCreateProjectDialog(context),
          ),
          ActionCard(
            icon: Icons.settings,
            title: '设置',
            subtitle: '配置 API 和参数',
            onTap: () => context.go('/settings'),
          ),
          const SizedBox(height: 24),
          Text('最近', style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          )),
          const SizedBox(height: 12),
          if (recentProjectsLimited.isNotEmpty)
            ...recentProjectsLimited.map((project) => ListTile(
              leading: const Icon(Icons.folder),
              title: Text(project.name),
              subtitle: const Text('主题'),
              onTap: () {
                context.read<ProjectProvider>().setCurrentProject(project);
                onChatSelected();
              },
            )),
          RecentChatList(onChatTap: (chatId) async {
            final chatProvider = context.read<ChatProvider>();
            final chat = await chatProvider.repository.getChat(chatId);
            if (chat != null && context.mounted) {
              await chatProvider.switchChat(chat);
              onChatSelected();
            }
          }),
        ],
      ),
    );
  }
}