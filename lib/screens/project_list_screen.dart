import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../app_scaffold.dart';
import '../domain/models/project.dart';
import '../providers/project_provider.dart';
import '../providers/chat_provider.dart';
import 'project_detail_screen.dart';

class ProjectListScreen extends StatelessWidget {
  const ProjectListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              final sidebar = dualSidebarKey.currentState;
              if (sidebar != null &&
                  sidebar.currentState != SidebarState.closed) {
                sidebar.closeAll();
              } else {
                context.go('/chat');
              }
            },
          ),
          title: const Text('主题'),
        ),
        Expanded(
          child: Consumer<ProjectProvider>(
            builder: (context, provider, _) {
              if (provider.isLoading) {
                return const Center(child: CircularProgressIndicator());
              }

              if (provider.projects.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.folder_open,
                        size: 64.0,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(height: 16.0),
                      Text(
                        '暂无主题',
                        style: TextStyle(
                          fontSize: 18.0,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                      const SizedBox(height: 8.0),
                      Text(
                        '点击右下角 + 创建第一个主题',
                        style: TextStyle(
                          fontSize: 14.0,
                          color: Theme.of(context)
                              .colorScheme
                              .outline
                              .withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(16.0),
                itemCount: provider.projects.where((p) => !p.isDefault).length,
                itemBuilder: (context, index) {
                  final nonDefault =
                      provider.projects.where((p) => !p.isDefault).toList();
                  final project = nonDefault[index];
                  return _ProjectCard(project: project);
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ProjectCard extends StatelessWidget {
  final Project project;

  const _ProjectCard({required this.project});

  @override
  Widget build(BuildContext context) {
    final isCurrent =
        context.watch<ProjectProvider>().currentProject.id == project.id;

    return Card(
      margin: const EdgeInsets.only(bottom: 12.0),
      child: ListTile(
        selected: isCurrent,
        selectedTileColor: Theme.of(context)
            .colorScheme
            .primaryContainer
            .withValues(alpha: 0.3),
        leading: CircleAvatar(
          backgroundColor: isCurrent
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.secondaryContainer,
          child: Icon(
            Icons.chat,
            color: isCurrent
                ? Theme.of(context).colorScheme.onPrimary
                : Theme.of(context).colorScheme.onSecondaryContainer,
          ),
        ),
        title: Text(
          project.name,
          style: TextStyle(
            fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        subtitle: project.systemPrompt.isNotEmpty
            ? Text(
                project.systemPrompt,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              )
            : null,
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            switch (value) {
              case 'settings':
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => ProjectDetailScreen(project: project),
                  ),
                );
              case 'delete':
                context.read<ProjectProvider>().deleteProject(project.id);
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'settings',
              child: Row(
                children: [
                  Icon(Icons.settings),
                  SizedBox(width: 8.0),
                  Text('设置'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  Icon(Icons.delete_outline, color: Colors.red),
                  SizedBox(width: 8.0),
                  Text('删除'),
                ],
              ),
            ),
          ],
        ),
        onTap: () {
          context.read<ProjectProvider>().setCurrentProject(project);
          context.read<ChatProvider>().loadChats(project.id);
          context.read<ChatProvider>().clearCurrentChat();
          context.go('/chat');
        },
      ),
    );
  }
}
