import 'package:flutter/material.dart';
import '../../utils/time_formatter.dart';

class ChatHistorySection extends StatelessWidget {
  final List chats;
  final Function(dynamic) onChatSelected;

  const ChatHistorySection({
    super.key,
    required this.chats,
    required this.onChatSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Text('对话记录',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            )),
        const SizedBox(height: 8),
        if (chats.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                '暂无对话记录',
                style: TextStyle(color: theme.colorScheme.outline),
              ),
            ),
          )
        else
          ...chats.map((chat) => ListTile(
                leading: const Icon(Icons.chat),
                title: Text(chat.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  formatRelativeTime(chat.updatedAt),
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.outline,
                  ),
                ),
                dense: true,
                onTap: () => onChatSelected(chat),
              )),
      ],
    );
  }
}
