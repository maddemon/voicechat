import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../domain/models/chat.dart' as models;
import '../providers/chat_provider.dart';

class RecentChatList extends StatefulWidget {
  final void Function(String chatId) onChatTap;

  const RecentChatList({
    super.key,
    required this.onChatTap,
  });

  @override
  State<RecentChatList> createState() => _RecentChatListState();
}

class _RecentChatListState extends State<RecentChatList> {
  List<models.Chat>? _recentChats;
  bool _isLoading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadRecentChats();
  }

  Future<void> _loadRecentChats() async {
    if (!_isLoading) return;
    try {
      final chatProvider = context.read<ChatProvider>();
      final chats = await chatProvider.repository.getRecentChats(3);
      if (mounted) {
        setState(() {
          _recentChats = chats;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16.0),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_recentChats == null || _recentChats!.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8.0),
        child: Text(
          '暂无最近的聊天记录',
          style: TextStyle(color: Theme.of(context).colorScheme.outline),
        ),
      );
    }

    return Column(
      children: _recentChats!.map((chat) {
        final title = chat.title.length > 30
            ? '${chat.title.substring(0, 30)}...'
            : chat.title;
        return ListTile(
          leading: const Icon(Icons.chat),
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            _formatTime(chat.updatedAt),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.outline,
            ),
          ),
          onTap: () => widget.onChatTap(chat.id),
        );
      }).toList(),
    );
  }

  static String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    if (diff.inDays < 7) return '${diff.inDays} 天前';
    return '${time.month}/${time.day}';
  }
}