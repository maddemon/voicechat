import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../database/database.dart';
import '../../providers/project_provider.dart';
import '../../utils/time_formatter.dart';

class DocumentListItem extends StatelessWidget {
  final DocumentMetaRow meta;
  final String projectId;
  final VoidCallback? onTap;
  final VoidCallback? onRefresh;
  final bool showSubtitle;
  final bool dense;

  const DocumentListItem({
    super.key,
    required this.meta,
    required this.projectId,
    this.onTap,
    this.onRefresh,
    this.showSubtitle = true,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final displayName = meta.displayName ?? meta.id;
    return ListTile(
      leading: Icon(Icons.description, size: dense ? null : 18),
      title: Text(
        displayName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: showSubtitle
          ? Text(
              formatRelativeTime(meta.lastModified),
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.outline,
              ),
            )
          : null,
      dense: dense,
      onTap: onTap,
      onLongPress: () => _showDocumentMenu(context),
    );
  }

  void _showDocumentMenu(BuildContext context) {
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
                _renameDocument(context, displayName);
              },
            ),
            ListTile(
              leading: const Icon(Icons.history),
              title: const Text('历史版本'),
              onTap: () {
                Navigator.of(ctx).pop();
                _showDocumentHistory(context, displayName);
              },
            ),
            ListTile(
              leading:
                  Icon(Icons.delete, color: Theme.of(ctx).colorScheme.error),
              title: Text('删除',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              onTap: () {
                Navigator.of(ctx).pop();
                _deleteDocument(context, displayName);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _renameDocument(
      BuildContext context, String currentDisplayName) async {
    final newName = await _showInputDialog(
      context: context,
      title: '修改文档名称',
      initialValue: currentDisplayName,
      label: '名称',
    );
    if (newName == null || newName.isEmpty || newName == currentDisplayName) {
      return;
    }
    if (!context.mounted) return;
    try {
      await context.read<ProjectProvider>().renameDocument(
            projectId,
            meta.id,
            newName,
          );
      onRefresh?.call();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('重命名失败: $e')),
        );
      }
    }
  }

  Future<void> _deleteDocument(BuildContext context, String displayName) async {
    final confirmed = await _showConfirmDialog(
      context: context,
      title: '删除文档',
      message: '确定要删除"$displayName"吗？此操作不可恢复。',
    );
    if (!confirmed || !context.mounted) return;
    try {
      await context.read<ProjectProvider>().removeDocument(
            projectId,
            meta.id,
          );
      onRefresh?.call();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('删除失败: $e')),
        );
      }
    }
  }

  void _showDocumentHistory(BuildContext context, String displayName) {
    showDialog(
      context: context,
      builder: (ctx) => _DocumentHistoryDialog(
        projectId: projectId,
        docId: meta.id,
        displayName: displayName,
      ),
    );
  }

  Future<String?> _showInputDialog({
    required BuildContext context,
    required String title,
    required String initialValue,
    required String label,
  }) {
    return showDialog<String>(
      context: context,
      builder: (ctx) {
        final controller = TextEditingController(text: initialValue);
        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isEmpty) return;
                Navigator.of(ctx).pop(value);
              },
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
  }

  Future<bool> _showConfirmDialog({
    required BuildContext context,
    required String title,
    required String message,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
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
    ).then((v) => v ?? false);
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
    final projectProvider = context.read<ProjectProvider>();

    return Dialog(
      child: FutureBuilder<List<String>>(
        future: projectProvider.listSnapshots(projectId, docId),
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
