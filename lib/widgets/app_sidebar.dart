import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_scaffold.dart';
import '../database/database.dart';
import '../domain/models/chat.dart';
import '../providers/chat_provider.dart';
import '../providers/navigation_stack_provider.dart';
import '../providers/project_provider.dart';
import '../services/document_service.dart';

class AppSidebar extends StatefulWidget {
  const AppSidebar({super.key});

  @override
  State<AppSidebar> createState() => _AppSidebarState();
}

class _AppSidebarState extends State<AppSidebar> {
  List<Chat> _allChats = [];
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
    final chatProvider = context.read<ChatProvider>();
    final projectProvider = context.read<ProjectProvider>();
    final projectId = projectProvider.currentProject.id;

    chatProvider.loadChats(projectId).then((_) {
      if (mounted) {
        setState(() => _allChats = List.from(chatProvider.chats));
      }
    });

    _loadDocuments(projectId);
  }

  Future<void> _loadDocuments(String projectId) async {
    final documentService = GetIt.instance<DocumentService>();
    final metas = await documentService.listDocumentMetas(projectId);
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
    await chatProvider.switchChat(chat);
    if (context.mounted) {
      dualSidebarKey.currentState?.closeAll();
      context.read<NavigationStackProvider>().navigate('/chat');
      context.go('/chat');
    }
  }

  Future<void> _renameChat(Chat chat) async {
    final newTitle = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final controller = TextEditingController(text: chat.title);
        return AlertDialog(
          title: const Text('修改聊天标题'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '标题',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
    if (newTitle != null && newTitle.isNotEmpty) {
      await context.read<ChatProvider>().updateChatTitle(chat.id, newTitle);
      if (mounted) {
        final index = _allChats.indexWhere((c) => c.id == chat.id);
        if (index >= 0) {
          setState(() {
            _allChats[index] = _allChats[index].copyWith(
              title: newTitle,
              updatedAt: DateTime.now(),
            );
          });
        }
      }
    }
  }

  Future<void> _deleteChat(Chat chat) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除聊天'),
        content: Text('确定要删除"${chat.title}"吗？此操作不可恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await context.read<ChatProvider>().deleteChat(chat.id);
      if (mounted) _loadData();
    }
  }

  Future<void> _renameDocument(String docId, String currentDisplayName) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final controller = TextEditingController(text: currentDisplayName);
        return AlertDialog(
          title: const Text('修改文档名称'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '名称',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final name = controller.text.trim();
                if (name.isEmpty) return;
                Navigator.of(ctx).pop(name);
              },
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
    if (newName != null &&
        newName.isNotEmpty &&
        newName != currentDisplayName) {
      try {
        final projectProvider = context.read<ProjectProvider>();
        final documentService = GetIt.instance<DocumentService>();
        await documentService.renameDocument(
          projectProvider.currentProject.id,
          docId,
          newName,
        );
        if (mounted) {
          _loadDocuments(projectProvider.currentProject.id);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('重命名失败: $e')),
          );
        }
      }
    }
  }

  Future<void> _deleteDocument(String docId, String displayName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除文档'),
        content: Text('确定要删除"$displayName"吗？此操作不可恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        final projectProvider = context.read<ProjectProvider>();
        final documentService = GetIt.instance<DocumentService>();
        await documentService.deleteDocument(
          projectProvider.currentProject.id,
          docId,
        );
        if (mounted) {
          _loadDocuments(projectProvider.currentProject.id);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('删除失败: $e')),
          );
        }
      }
    }
  }

  void _showChatMenu(Chat chat) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('修改标题'),
              onTap: () {
                Navigator.of(ctx).pop();
                _renameChat(chat);
              },
            ),
            ListTile(
              leading:
                  Icon(Icons.delete, color: Theme.of(ctx).colorScheme.error),
              title: Text('删除',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              onTap: () {
                Navigator.of(ctx).pop();
                _deleteChat(chat);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showDocumentMenu(DocumentMetaRow meta) {
    final displayName = meta.displayName ?? meta.id;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('修改名称'),
              onTap: () {
                Navigator.of(ctx).pop();
                _renameDocument(meta.id, displayName);
              },
            ),
            ListTile(
              leading: const Icon(Icons.history),
              title: const Text('历史版本'),
              onTap: () {
                Navigator.of(ctx).pop();
                _showDocumentHistory(meta.id, displayName);
              },
            ),
            ListTile(
              leading:
                  Icon(Icons.delete, color: Theme.of(ctx).colorScheme.error),
              title: Text('删除',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              onTap: () {
                Navigator.of(ctx).pop();
                _deleteDocument(meta.id, displayName);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showDocumentHistory(String docId, String displayName) {
    showDialog(
      context: context,
      builder: (ctx) => _DocumentHistoryDialog(
        projectId: context.read<ProjectProvider>().currentProject.id,
        docId: docId,
        displayName: displayName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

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
                : _buildDocumentList(colorScheme),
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
    if (_allChats.isEmpty) {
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

    final grouped = _groupChats(_allChats);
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
          ...entry.value.map((chat) => _buildChatItem(chat, colorScheme)),
        ];
      }).toList(),
    );
  }

  Widget _buildChatItem(Chat chat, ColorScheme colorScheme) {
    final chatProvider = context.read<ChatProvider>();
    final isActive = chatProvider.currentChat?.id == chat.id;
    return ListTile(
      selected: isActive,
      selectedTileColor: colorScheme.primaryContainer.withValues(alpha: 0.3),
      leading: const Icon(Icons.chat, size: 18),
      title: Text(
        chat.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => _switchToChat(chat),
      onLongPress: () => _showChatMenu(chat),
    );
  }

  Widget _buildDocumentList(ColorScheme colorScheme) {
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
        return _buildDocumentItem(meta, colorScheme);
      }).toList(),
    );
  }

  Widget _buildDocumentItem(DocumentMetaRow meta, ColorScheme colorScheme) {
    final displayName = meta.displayName ?? meta.id;
    return ListTile(
      leading: const Icon(Icons.description, size: 18),
      title: Text(
        displayName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () {
        dualSidebarKey.currentState?.closeAll();
        final projectProvider = context.read<ProjectProvider>();
        context.push(
          '/document-viewer?projectId=${Uri.encodeComponent(projectProvider.currentProject.id)}&documentId=${Uri.encodeComponent(meta.id)}',
        );
      },
      onLongPress: () => _showDocumentMenu(meta),
    );
  }
}

class _DocumentHistoryDialog extends StatelessWidget {
  final String projectId;
  final String docId;
  final String displayName;

  const _DocumentHistoryDialog({
    required this.projectId,
    required this.docId,
    required this.displayName,
  });

  @override
  Widget build(BuildContext context) {
    final documentService = GetIt.instance<DocumentService>();

    return Dialog(
      child: FutureBuilder<List<String>>(
        future: documentService.listSnapshots(projectId, docId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox(
              height: 200,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final snapshots = snapshot.data ?? [];
          return SizedBox(
            width: double.maxFinite,
            height: 400,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    '$displayName - 历史版本',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (snapshots.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('暂无历史版本'),
                  )
                else
                  Expanded(
                    child: ListView.builder(
                      itemCount: snapshots.length,
                      itemBuilder: (context, index) {
                        final ts = snapshots[index];
                        final dt =
                            DateTime.fromMillisecondsSinceEpoch(int.parse(ts));
                        return ListTile(
                          leading: const Icon(Icons.history),
                          title: Text(
                            '${dt.year}-'
                            '${dt.month.toString().padLeft(2, '0')}-'
                            '${dt.day.toString().padLeft(2, '0')} '
                            '${dt.hour.toString().padLeft(2, '0')}:'
                            '${dt.minute.toString().padLeft(2, '0')}',
                          ),
                        );
                      },
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('关闭'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
