import 'package:flutter/material.dart';
import '../../domain/models/chat.dart';
import 'chat_list_item.dart';

class ChatHistorySection extends StatelessWidget {
  final List<Chat> chats;
  final Function(Chat) onChatSelected;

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
          ...chats.take(3).map((chat) => ChatListItem(
                chat: chat,
                dense: true,
                onTap: () => onChatSelected(chat),
              )),
      ],
    );
  }
}
