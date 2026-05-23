import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_scaffold.dart';
import '../database/database.dart';
import '../domain/models/chat.dart';
import '../providers/chat_provider.dart';
import '../providers/navigation_stack_provider.dart';
import '../providers/project_provider.dart';
import 'project/chat_list_item.dart';
import 'project/document_list_item.dart';

class AppSidebar extends StatefulWidget {
  const AppSidebar({super.key});

  @override
  State<AppSidebar> createState() => _AppSidebarState();
}

class _AppSidebarState extends State<AppSidebar> {
  List<DocumentMetaRow> _allDocumentMetas = [];

  int get _selectedSegment =>
      dualSidebarKey.currentState?.selectedSidebarSegment ?? 0;

  void _setSelectedSegment(int value) {
    if (dualSidebarKey.currentState != null) {
      dualSidebarKey.currentState!.selectedSidebarSegment = value;
    }
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      dualSidebarKey.currentState?.setSidebarChangeListener(() {
        if (mounted) setState(() {});
      });
      _loadData();
    });
  }

  @override
  void dispose() {
    dualSidebarKey.currentState?.setSidebarChangeListener(null);
    super.dispose();
  }

  void _loadData() {
    final projectProvider = context.read<ProjectProvider>();
    final projectId = projectProvider.currentProject.id;

    context.read<ChatProvider>().loadChats(projectId);

    _loadDocuments(projectId);
  }

  Future<void> _loadDocuments(String projectId) async {
    final metas =
        await context.read<ProjectProvider>().listDocumentMetas(projectId);
    if (mounted) {
      setState(() => _allDocumentMetas = metas);
    }
  }

  String _timeGroupKey(DateTime dt) {
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return '今天';
    }
    final diff = now.difference(dt);
    if (diff.inDays <= 7) return '7天内';
    if (diff.inDays <= 30) return '30天内';
    return '${dt.year}年${dt.month}月';
  }

  Map<String, List<Chat>> _groupChats(List<Chat> chats) {
    final grouped = <String, List<Chat>>{};
    for (final chat in chats) {
      final key = _timeGroupKey(chat.updatedAt);
      grouped.putIfAbsent(key, () => []).add(chat);
    }
    final orderedKeys = ['今天', '7天内', '30天内'];
    final sorted = <String, List<Chat>>{};
    for (final key in orderedKeys) {
      if (grouped.containsKey(key)) {
        sorted[key] = grouped[key]!;
      }
    }
    final others = grouped.keys.where((k) => !orderedKeys.contains(k)).toList()
      ..sort((a, b) => b.compareTo(a));
    for (final key in others) {
      sorted[key] = grouped[key]!;
    }
    return sorted;
  }

  void _switchToChat(Chat chat) async {
    final chatProvider = context.read<ChatProvider>();
    final navProvider = context.read<NavigationStackProvider>();
    final router = GoRouter.of(context);
    await chatProvider.switchChat(chat);
    if (context.mounted) {
      dualSidebarKey.currentState?.closeAll();
      navProvider.navigate('/chat');
      router.go('/chat');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final projectId = context.read<ProjectProvider>().currentProject.id;

    return Material(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
            child: Row(
              children: [
                Icon(Icons.favorite, color: colorScheme.primary, size: 28),
                const SizedBox(width: 8),
                Text(
                  '心旅',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.folder),
                  title: const Text('所有主题'),
                  onTap: () {
                    dualSidebarKey.currentState?.closeAll();
                    context
                        .read<NavigationStackProvider>()
                        .navigate('/projects');
                    context.go('/projects');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.search),
                  title: const Text('搜索'),
                  onTap: () {
                    dualSidebarKey.currentState?.closeAll();
                    context.read<NavigationStackProvider>().navigate('/search');
                    context.go('/search');
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Container(
              decoration: BoxDecoration(
                color:
                    colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _setSelectedSegment(0),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _selectedSegment == 0
                              ? colorScheme.primaryContainer
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '聊天',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: _selectedSegment == 0
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: _selectedSegment == 0
                                ? colorScheme.onPrimaryContainer
                                : colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _setSelectedSegment(1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _selectedSegment == 1
                              ? colorScheme.primaryContainer
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '文档',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: _selectedSegment == 1
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: _selectedSegment == 1
                                ? colorScheme.onPrimaryContainer
                                : colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _selectedSegment == 0
                ? _buildChatList(colorScheme)
                : _buildDocumentList(colorScheme, projectId),
          ),
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: colorScheme.outlineVariant),
              ),
            ),
            child: ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('设置'),
              onTap: () {
                dualSidebarKey.currentState?.closeAll();
                context.read<NavigationStackProvider>().navigate('/settings');
                context.go('/settings');
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatList(ColorScheme colorScheme) {
    final chats = context.watch<ChatProvider>().chats;
    if (chats.isEmpty) {
      return Center(
        child: Text(
          '暂无聊天记录',
          style: TextStyle(
            fontSize: 14,
            color: colorScheme.outline.withValues(alpha: 0.6),
          ),
        ),
      );
    }

    final grouped = _groupChats(chats);
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: grouped.entries.expand((entry) {
        return [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              entry.key,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colorScheme.outline,
              ),
            ),
          ),
          ...entry.value.map((chat) => ChatListItem(
                chat: chat,
                selected:
                    context.read<ChatProvider>().currentChat?.id == chat.id,
                showSubtitle: false,
                onTap: () => _switchToChat(chat),
                onRefresh: () {
                  if (mounted) _loadData();
                },
              )),
        ];
      }).toList(),
    );
  }

  Widget _buildDocumentList(ColorScheme colorScheme, String projectId) {
    if (_allDocumentMetas.isEmpty) {
      return Center(
        child: Text(
          '暂无文档',
          style: TextStyle(
            fontSize: 14,
            color: colorScheme.outline.withValues(alpha: 0.6),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: _allDocumentMetas.map((meta) {
        return DocumentListItem(
          meta: meta,
          projectId: projectId,
          showSubtitle: false,
          onTap: () {
            dualSidebarKey.currentState?.closeAll();
            context.push(
              '/document-viewer?projectId=${Uri.encodeComponent(projectId)}&documentId=${Uri.encodeComponent(meta.id)}',
            );
          },
          onRefresh: () {
            if (mounted) _loadDocuments(projectId);
          },
        );
      }).toList(),
    );
  }
}
