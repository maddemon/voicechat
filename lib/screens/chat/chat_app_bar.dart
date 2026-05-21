import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../app_scaffold.dart';
import '../../providers/chat_provider.dart';
import '../../providers/project_provider.dart';
import '../../providers/voice_chat_orchestrator.dart';

class ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  final bool isStreaming;
  final VoidCallback onStop;
  final VoidCallback onNewChat;

  const ChatAppBar({
    super.key,
    required this.isStreaming,
    required this.onStop,
    required this.onNewChat,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: GoRouterState.of(context).matchedLocation == '/settings'
          ? IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => context.go('/chat'),
            )
          : IconButton(
              icon: const Icon(Icons.menu),
              onPressed: () => dualSidebarKey.currentState?.openLeftSidebar(),
            ),
      title: _buildTitle(context),
      centerTitle: true,
      actions: [
        _buildBluetoothIcon(context),
        Consumer<ChatProvider>(
          builder: (context, chatProvider, _) {
            if (chatProvider.focusDocument == null) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(right: 4.0),
              child: ActionChip(
                avatar: const Icon(Icons.description, size: 16.0),
                label: Text(chatProvider.focusDocument!),
                onPressed: () =>
                    dualSidebarKey.currentState?.openRightSidebar(),
              ),
            );
          },
        ),
        if (isStreaming)
          IconButton(
            icon: const Icon(Icons.stop),
            onPressed: onStop,
            tooltip: '停止生成',
          ),
        IconButton(
          icon: const Icon(Icons.add),
          onPressed: onNewChat,
          tooltip: '新对话',
        ),
      ],
    );
  }

  Widget _buildBluetoothIcon(BuildContext context) {
    return Consumer<VoiceChatOrchestrator>(
      builder: (context, orchestrator, _) {
        final mode = orchestrator.mode;
        final isInConversation = mode != ConversationMode.idle;

        Color iconColor;
        if (isInConversation) {
          switch (mode) {
            case ConversationMode.recording:
              iconColor = Colors.green;
              break;
            case ConversationMode.speaking:
              iconColor = Colors.purple;
              break;
            case ConversationMode.processing:
              iconColor = Colors.orange;
              break;
            case ConversationMode.listening:
              iconColor = Colors.blue;
              break;
            default:
              iconColor = Colors.green;
          }
        } else {
          iconColor = Colors.grey;
        }

        return IconButton(
          icon: Icon(
            Icons.headset_mic,
            color: iconColor,
          ),
          onPressed: () => orchestrator.toggleConversationMode(),
          tooltip: isInConversation ? '退出对话模式' : '进入对话模式',
        );
      },
    );
  }

  Widget _buildTitle(BuildContext context) {
    return Consumer<ChatProvider>(
      builder: (context, chatProvider, _) {
        final projectProvider = context.watch<ProjectProvider>();
        final chat = chatProvider.currentChat;
        if (chat == null) {
          if (projectProvider.currentProject.isDefault) {
            return const SizedBox.shrink();
          }
          return Text(projectProvider.currentProject.name);
        }
        return Text(chat.title);
      },
    );
  }
}
