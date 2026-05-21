import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../domain/models/project.dart';
import '../providers/chat_provider.dart';
import '../providers/navigation_stack_provider.dart';
import '../providers/project_provider.dart';
import '../utils/dialogs.dart';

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
    final recentProjects =
        List<Project>.from(projectProvider.projects.where((p) => !p.isDefault))
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final recentProjectsLimited = recentProjects.length > 3
        ? recentProjects.sublist(0, 3)
        : recentProjects;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(Icons.favorite, size: 64, color: Colors.pink),
          const SizedBox(height: 12),
          Text('心旅',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
              )),
          const SizedBox(height: 8),
          Text(
            '你的 AI 语音伴侣，随时陪伴，暖心交流',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
          const SizedBox(height: 40),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('我的主题',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  )),
              IconButton(
                icon: const Icon(Icons.add),
                tooltip: '新建主题',
                onPressed: () => showCreateProjectDialog(context),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (recentProjectsLimited.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  '暂无主题，点击右侧 + 创建',
                  style: TextStyle(color: theme.colorScheme.outline),
                ),
              ),
            )
          else
            ...recentProjectsLimited.map((project) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.folder),
                  title: Text(project.name),
                  subtitle: Text(
                    '文档 ${project.documents.length}',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                  onTap: () {
                    context.read<ProjectProvider>().setCurrentProject(project);
                    context.read<ChatProvider>().loadChats(project.id);
                    onChatSelected();
                  },
                )),
          if (recentProjects.length > 3)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () {
                  context.read<NavigationStackProvider>().navigate('/projects');
                  context.go('/projects');
                },
                child: Text('查看全部 (${recentProjects.length})'),
              ),
            ),
        ],
      ),
    );
  }
}
