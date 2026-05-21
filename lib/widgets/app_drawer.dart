import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_scaffold.dart';
import '../domain/models/project.dart';
import '../providers/chat_provider.dart';
import '../providers/navigation_stack_provider.dart';
import '../providers/project_provider.dart';
import '../utils/dialogs.dart';
import '../utils/time_formatter.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Drawer(
      child: Column(
        children: [
          GestureDetector(
            onTap: () {
              final chatProvider = context.read<ChatProvider>();
              final projectProvider = context.read<ProjectProvider>();
              chatProvider.clearCurrentChat();
              projectProvider.clearCurrentProject();
              dualSidebarKey.currentState?.closeAll();
              context.go('/chat');
            },
            child: Container(
              padding: const EdgeInsets.fromLTRB(16.0, 24.0, 16.0, 8.0),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20.0,
                    backgroundColor: colorScheme.primary,
                    child: Icon(
                      Icons.headset_mic,
                      color: colorScheme.onPrimary,
                      size: 20.0,
                    ),
                  ),
                  const SizedBox(width: 12.0),
                  Text(
                    '心旅',
                    style: TextStyle(
                      color: colorScheme.onPrimaryContainer,
                      fontSize: 18.0,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Consumer2<ChatProvider, ProjectProvider>(
              builder: (context, chatProvider, projectProvider, _) {
                const int maxDisplay = 5;
                final chats = chatProvider.chats;
                final projects = projectProvider.projects
                    .where((p) => !p.isDefault)
                    .toList();

                return ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 4.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '主题',
                            style: TextStyle(
                              fontSize: 12.0,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.outline,
                            ),
                          ),
                          _DrawerMenuItem(
                            icon: Icons.add,
                            title: '新建',
                            isCompact: true,
                            onTap: () {
                              dualSidebarKey.currentState?.closeAll();
                              showCreateProjectDialog(context);
                            },
                          ),
                        ],
                      ),
                    ),

                    if (projects.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16.0, vertical: 8.0),
                        child: Text(
                          '暂无主题',
                          style: TextStyle(
                            fontSize: 13.0,
                            color: colorScheme.outline.withValues(alpha: 0.7),
                          ),
                        ),
                      )
                    else
                      ...projects.take(maxDisplay).map((project) {
                        final isCurrent =
                            projectProvider.currentProject.id == project.id;
                        return _DrawerMenuItem(
                          icon: Icons.folder_open,
                          title: project.name,
                          isSelected: isCurrent,
                          trailing: isCurrent
                              ? IconButton(
                                  icon: const Icon(Icons.close, size: 18),
                                  tooltip: '取消选中',
                                  onPressed: () {
                                    projectProvider.clearCurrentProject();
                                    chatProvider.loadChats(Project.defaultId);
                                    chatProvider.clearCurrentChat();
                                    dualSidebarKey.currentState?.closeAll();
                                    context.go('/chat');
                                  },
                                )
                              : null,
                          onTap: () {
                            if (isCurrent) {
                              projectProvider.clearCurrentProject();
                              chatProvider.loadChats(Project.defaultId);
                              chatProvider.clearCurrentChat();
                            } else {
                              projectProvider.setCurrentProject(project);
                              chatProvider.loadChats(project.id);
                              chatProvider.clearCurrentChat();
                            }
                            dualSidebarKey.currentState?.closeAll();
                            context.go('/chat');
                          },
                        );
                      }),

                    if (projects.length > maxDisplay)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: TextButton(
                          onPressed: () {
                            context
                                .read<NavigationStackProvider>()
                                .navigate('/projects');
                            dualSidebarKey.currentState?.closeAll();
                            context.go('/projects');
                          },
                          child: Text(
                            '查看全部主题 (${projects.length})',
                            style: TextStyle(
                              fontSize: 13.0,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ),

                    const Divider(),

                    // 聊天记录区
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 4.0),
                      child: Text(
                        '聊天记录',
                        style: TextStyle(
                          fontSize: 12.0,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.outline,
                        ),
                      ),
                    ),

                    if (chats.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16.0, vertical: 8.0),
                        child: Text(
                          '暂无聊天记录',
                          style: TextStyle(
                            fontSize: 13.0,
                            color: colorScheme.outline.withValues(alpha: 0.7),
                          ),
                        ),
                      )
                    else ...[
                      ...chats.take(maxDisplay).map((chat) {
                        final isCurrent =
                            chatProvider.currentChat?.id == chat.id;
                        return _DrawerMenuItem(
                          icon: Icons.chat,
                          title: chat.title,
                          subtitle: formatRelativeTime(chat.updatedAt),
                          isSelected: isCurrent,
                          onTap: () async {
                            await chatProvider.switchChat(chat);
                            if (context.mounted) {
                              dualSidebarKey.currentState?.closeAll();
                              context.go('/chat');
                            }
                          },
                        );
                      }),
                      if (chats.length > maxDisplay)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          child: TextButton(
                            onPressed: () {
                              context
                                  .read<NavigationStackProvider>()
                                  .navigate('/chats');
                              dualSidebarKey.currentState?.closeAll();
                              context.go('/chats');
                            },
                            child: Text(
                              '查看全部 (${chats.length})',
                              style: TextStyle(
                                fontSize: 13.0,
                                color: colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: colorScheme.outlineVariant),
              ),
            ),
            child: _DrawerMenuItem(
              icon: Icons.settings,
              title: '设置',
              onTap: () {
                context
                    .read<NavigationStackProvider>()
                    .navigate('/settings');
                dualSidebarKey.currentState?.closeAll();
                context.go('/settings');
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawerMenuItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool isSelected;
  final bool isCompact;
  final Widget? trailing;
  final VoidCallback onTap;

  const _DrawerMenuItem({
    required this.icon,
    required this.title,
    this.subtitle,
    this.isSelected = false,
    this.isCompact = false,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (isCompact) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 4),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13.0,
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: null,
      trailing: trailing,
      selected: isSelected,
      onTap: onTap,
    );
  }
}


