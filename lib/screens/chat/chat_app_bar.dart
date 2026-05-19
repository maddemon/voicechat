import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_scaffold.dart';
import '../../providers/chat_provider.dart';
import '../../providers/project_provider.dart';

/// AppBar for ChatScreen
/// Extracted from chat_screen.dart to reduce file length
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
      leading: IconButton(
        icon: const Icon(Icons.menu),
        onPressed: () => scaffoldKey.currentState?.openDrawer(),
      ),
      title: _buildTitle(context),
      centerTitle: true,
      actions: [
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

  Widget _buildTitle(BuildContext context) {
    return Consumer<ChatProvider>(
      builder: (context, chatProvider, _) {
        final projectProvider = context.watch<ProjectProvider>();
        final chatTitle = chatProvider.currentChat?.title ?? '对话';
        if (projectProvider.currentProject != null) {
          return Text('${projectProvider.currentProject!.name} - $chatTitle');
        }
        return Text(chatTitle);
      },
    );
  }
}
