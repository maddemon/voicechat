import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../providers/chat_provider.dart';
import '../providers/project_provider.dart';
import '../utils/dialogs.dart';

String _formatChatDate(DateTime date) {
  final now = DateTime.now();
  final diff = now.difference(date);

  if (diff.inMinutes < 1) return '刚刚';
  if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
  if (diff.inDays < 1) return '${diff.inHours} 小时前';
  if (diff.inDays < 7) return '${diff.inDays} 天前';

  return '${date.month}/${date.day}';
}

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Drawer(
      child: Column(
        children: [
          Container(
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

          Expanded(
            child: Consumer2<ChatProvider, ProjectProvider>(
              builder: (context, chatProvider, projectProvider, _) {
                const int maxDisplay = 5;
                final chats = chatProvider.chats;
                final projects = projectProvider.projects;

                return ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 4.0),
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
                        final isCurrent = chatProvider.currentChat?.id == chat.id;
                        return _DrawerMenuItem(
                          icon: Icons.chat,
                          title: chat.title,
                          subtitle: _formatChatDate(chat.updatedAt),
                          isSelected: isCurrent,
                          onTap: () {
                            chatProvider.switchChat(chat);
                            Navigator.pop(context);
                          },
                        );
                      }),
                      if (chats.length > maxDisplay)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          child: TextButton(
                            onPressed: () {
                              context.go('/chats');
                              Navigator.pop(context);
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

                    const Divider(),

                    Padding(
                      padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 4.0),
                      child: Text(
                        'Projects',
                        style: TextStyle(
                          fontSize: 12.0,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.outline,
                        ),
                      ),
                    ),

                    _DrawerMenuItem(
                      icon: Icons.add,
                      title: '新建 Project',
                      onTap: () {
                        Navigator.pop(context);
                        showCreateProjectDialog(context);
                      },
                    ),

                    if (projects.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16.0, vertical: 8.0),
                        child: Text(
                          '暂无 Project',
                          style: TextStyle(
                            fontSize: 13.0,
                            color: colorScheme.outline.withValues(alpha: 0.7),
                          ),
                        ),
                      )
                    else
                      ...projects.take(maxDisplay).map((project) {
                        final isCurrent = projectProvider.currentProject?.id == project.id;
                        return _DrawerMenuItem(
                          icon: Icons.folder_open,
                          title: project.name,
                          isSelected: isCurrent,
                          onTap: () {
                            if (isCurrent) {
                              projectProvider.clearCurrentProject();
                              chatProvider.loadChats(null);
                              chatProvider.clearCurrentChat();
                            } else {
                              projectProvider.setCurrentProject(project);
                              chatProvider.loadChats(project.id);
                              chatProvider.clearCurrentChat();
                            }
                            Navigator.pop(context);
                          },
                        );
                      }),

                    if (projects.length > maxDisplay)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: TextButton(
                          onPressed: () {
                            context.go('/projects');
                            Navigator.pop(context);
                          },
                          child: Text(
                            '查看更多 Projects (${projects.length})',
                            style: TextStyle(
                              fontSize: 13.0,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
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
                context.go('/settings');
                Navigator.pop(context);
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
  final VoidCallback onTap;

  const _DrawerMenuItem({
    required this.icon,
    required this.title,
    this.subtitle,
    this.isSelected = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle != null ? Text(
        subtitle!,
        style: TextStyle(
          fontSize: 12.0,
          color: Theme.of(context).colorScheme.outline,
        ),
      ) : null,
      selected: isSelected,
      selectedTileColor: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.3),
      selectedColor: Theme.of(context).colorScheme.primary,
      onTap: onTap,
    );
  }
}