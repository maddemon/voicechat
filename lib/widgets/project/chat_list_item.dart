import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../domain/models/chat.dart';
import '../../providers/chat_provider.dart';
import '../../providers/navigation_stack_provider.dart';
import '../../utils/time_formatter.dart';
import '../app_dialogs.dart';

class ChatListItem extends StatelessWidget {
  final Chat chat;
  final VoidCallback? onTap;
  final VoidCallback? onRefresh;
  final bool selected;
  final bool showSubtitle;
  final bool dense;

  const ChatListItem({
    super.key,
    required this.chat,
    this.onTap,
    this.onRefresh,
    this.selected = false,
    this.showSubtitle = true,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      selected: selected,
      selectedTileColor: colorScheme.primaryContainer.withValues(alpha: 0.3),
      leading: Icon(Icons.chat, size: dense ? null : 18),
      title: Text(
        chat.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: showSubtitle
          ? Text(
              formatRelativeTime(chat.updatedAt),
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.outline,
              ),
            )
          : null,
      dense: dense,
      onTap: onTap,
      onLongPress: () => _showChatMenu(context),
    );
  }

  void _showChatMenu(BuildContext context) {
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
                _renameChat(context);
              },
            ),
            ListTile(
              leading:
                  Icon(Icons.delete, color: Theme.of(ctx).colorScheme.error),
              title: Text('删除',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              onTap: () {
                Navigator.of(ctx).pop();
                _deleteChat(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _renameChat(BuildContext context) async {
    final newTitle = await AppInputDialog.show(
      context: context,
      title: '修改聊天标题',
      initialValue: chat.title,
      label: '标题',
    );
    if (newTitle != null && newTitle.isNotEmpty && context.mounted) {
      await context.read<ChatProvider>().updateChatTitle(chat.id, newTitle);
      onRefresh?.call();
    }
  }

  Future<void> _deleteChat(BuildContext context) async {
    final chatProvider = context.read<ChatProvider>();
    final isCurrentChat = chatProvider.currentChat?.id == chat.id;
    final confirmed = await AppConfirmDialog.show(
      context: context,
      title: '删除聊天',
      message: '确定要删除"${chat.title}"吗？此操作不可恢复。',
    );
    if (confirmed && context.mounted) {
      await chatProvider.deleteChat(chat.id);
      onRefresh?.call();
      if (isCurrentChat && context.mounted) {
        context.read<NavigationStackProvider>().navigate('/chat');
        context.go('/chat');
      }
    }
  }
}
