import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_scaffold.dart';
import '../providers/chat_provider.dart';
import '../providers/navigation_stack_provider.dart';
import '../utils/time_formatter.dart';
import '../widgets/app_dialogs.dart';
import '../widgets/empty_state_view.dart';

class ChatListScreen extends StatelessWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppBar(
          leading: GoRouterState.of(context).matchedLocation == '/settings'
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => context.go('/chat'),
                )
              : IconButton(
                  icon: const Icon(Icons.menu),
                  onPressed: () =>
                      dualSidebarKey.currentState?.openLeftSidebar(),
                ),
          title: const Text('聊天记录'),
        ),
        Expanded(
          child: Consumer<ChatProvider>(
            builder: (context, chatProvider, _) {
              if (chatProvider.chats.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.chat_bubble_outline,
                  title: '暂无聊天记录',
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(16.0),
                itemCount: chatProvider.chats.length,
                itemBuilder: (context, index) {
                  final chat = chatProvider.chats[index];
                  final isCurrent = chatProvider.currentChat?.id == chat.id;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8.0),
                    child: ListTile(
                      selected: isCurrent,
                      selectedTileColor: Theme.of(context)
                          .colorScheme
                          .primaryContainer
                          .withValues(alpha: 0.3),
                      leading: CircleAvatar(
                        backgroundColor: isCurrent
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.secondaryContainer,
                        child: Icon(
                          Icons.chat,
                          color: isCurrent
                              ? Theme.of(context).colorScheme.onPrimary
                              : Theme.of(context)
                                  .colorScheme
                                  .onSecondaryContainer,
                        ),
                      ),
                      title: Text(
                        chat.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        formatRelativeTime(chat.updatedAt),
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                      trailing: IconButton(
                        icon: Icon(
                          Icons.delete_outline,
                          color: Colors.red.shade400,
                        ),
                        onPressed: () async {
                          final isCurrentChat =
                              chatProvider.currentChat?.id == chat.id;
                          final confirmed = await AppConfirmDialog.show(
                            context: context,
                            title: '删除对话',
                            message: '确定要删除"${chat.title}"吗？',
                          );
                          if (confirmed) {
                            await chatProvider.deleteChat(chat.id);
                            if (isCurrentChat && context.mounted) {
                              final navProvider =
                                  context.read<NavigationStackProvider>();
                              navProvider.navigate('/chat');
                              context.go('/chat');
                            }
                          }
                        },
                      ),
                      onTap: () async {
                        final navProvider =
                            context.read<NavigationStackProvider>();
                        final router = GoRouter.of(context);
                        await chatProvider.switchChat(chat);
                        if (context.mounted) {
                          navProvider.navigate('/chat');
                          router.go('/chat');
                        }
                      },
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
