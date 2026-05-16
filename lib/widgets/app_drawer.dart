import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../providers/project_provider.dart';
import '../providers/settings_provider.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Drawer(
      child: Column(
        children: [
          DrawerHeader(
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                CircleAvatar(
                  radius: 28.0,
                  backgroundColor: colorScheme.primary,
                  child: Icon(
                    Icons.headset_mic,
                    color: colorScheme.onPrimary,
                    size: 28.0,
                  ),
                ),
                const SizedBox(height: 12.0),
                Text(
                  'VoiceChat',
                  style: TextStyle(
                    color: colorScheme.onPrimaryContainer,
                    fontSize: 20.0,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4.0),
                Consumer<SettingsProvider>(
                  builder: (context, provider, _) {
                    return Text(
                      provider.hasApiKey ? 'API Key 已配置' : '请配置 API Key',
                      style: TextStyle(
                        color: colorScheme.onPrimaryContainer.withValues(alpha: 0.7),
                        fontSize: 13.0,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          // 聊天记录 + Projects 列表
          Expanded(
            child: Consumer<ProjectProvider>(
              builder: (context, provider, _) {
                const int maxDisplay = 5;
                final projects = provider.projects;
                final hasProjects = projects.isNotEmpty;

                return ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    // 聊天记录区域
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

                    // 当前对话（非 project 聊天）
                    _DrawerMenuItem(
                      icon: Icons.chat,
                      title: '当前对话',
                      isSelected: provider.currentProject == null,
                      onTap: () {
                        provider.clearCurrentProject();
                        context.go('/chat');
                        Scaffold.maybeOf(context)?.closeDrawer();
                      },
                    ),

                    // 最近的项目（作为聊天记录显示）
                    ...projects.take(maxDisplay).map((project) {
                      return _DrawerMenuItem(
                        icon: Icons.folder,
                        title: project.name,
                        isSelected: provider.currentProject?.id == project.id,
                        onTap: () {
                          provider.setCurrentProject(project);
                          context.go('/chat');
                          Scaffold.maybeOf(context)?.closeDrawer();
                        },
                      );
                    }),

                    // 查看更多聊天记录
                    if (projects.length > maxDisplay)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: TextButton(
                          onPressed: () {
                            context.go('/projects');
                            Scaffold.maybeOf(context)?.closeDrawer();
                          },
                          child: Text(
                            '查看更多聊天记录 (${projects.length})',
                            style: TextStyle(
                              fontSize: 13.0,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ),

                    const Divider(),

                    // Projects 区域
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

                    if (!hasProjects)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16.0,
                          vertical: 8.0,
                        ),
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
                        return _DrawerMenuItem(
                          icon: Icons.folder_open,
                          title: project.name,
                          isSelected: provider.currentProject?.id == project.id,
                          onTap: () {
                            provider.setCurrentProject(project);
                            context.go('/chat');
                            Scaffold.maybeOf(context)?.closeDrawer();
                          },
                        );
                      }),

                    // 查看更多 Projects
                    if (projects.length > maxDisplay)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: TextButton(
                          onPressed: () {
                            context.go('/projects');
                            Scaffold.maybeOf(context)?.closeDrawer();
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

          // 底部导航
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: colorScheme.outlineVariant),
              ),
            ),
            child: Column(
              children: [
                _DrawerMenuItem(
                  icon: Icons.settings,
                  title: '设置',
                  onTap: () {
                    context.go('/settings');
                    Scaffold.maybeOf(context)?.closeDrawer();
                  },
                ),
              ],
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
  final bool isSelected;
  final VoidCallback onTap;

  const _DrawerMenuItem({
    required this.icon,
    required this.title,
    this.isSelected = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      selected: isSelected,
      selectedTileColor: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.3),
      selectedColor: Theme.of(context).colorScheme.primary,
      onTap: onTap,
    );
  }
}