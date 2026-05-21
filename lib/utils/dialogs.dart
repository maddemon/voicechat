import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../domain/models/project.dart';
import '../providers/project_provider.dart';
import '../providers/chat_provider.dart';

void showCreateProjectDialog(BuildContext context) {
  final nameController = TextEditingController();
  final promptController = TextEditingController();

  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('创建主题'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameController,
            decoration: const InputDecoration(
              labelText: '名称',
              hintText: '例如：英语口语教练',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16.0),
          TextField(
            controller: promptController,
            decoration: const InputDecoration(
              labelText: 'System Prompt（可选）',
              hintText: '你是一个英语口语教练...',
              border: OutlineInputBorder(),
            ),
            maxLines: 3,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () async {
            if (nameController.text.trim().isNotEmpty) {
              final project =
                  await context.read<ProjectProvider>().createProject(
                        CreateProjectInput(
                          name: nameController.text.trim(),
                          systemPrompt: promptController.text.trim(),
                        ),
                      );
              if (context.mounted) {
                context.read<ChatProvider>().loadChats(project.id);
                context.read<ChatProvider>().clearCurrentChat();
                Navigator.pop(context);
                context.go('/chat');
              }
            }
          },
          child: const Text('创建'),
        ),
      ],
    ),
  );
}
