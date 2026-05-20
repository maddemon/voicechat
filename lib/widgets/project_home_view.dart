import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../domain/models/project.dart';
import '../providers/chat_provider.dart';
import '../providers/project_provider.dart';
import 'project/project_header.dart';
import 'project/document_list_section.dart';
import 'project/chat_history_section.dart';
import 'project/fullscreen_editor.dart';

class ProjectHomeView extends StatelessWidget {
  final Project project;
  final VoidCallback onNewChat;
  final VoidCallback onChatSelected;

  const ProjectHomeView({
    super.key,
    required this.project,
    required this.onNewChat,
    required this.onChatSelected,
  });

  @override
  Widget build(BuildContext context) {
    final chatProvider = context.watch<ChatProvider>();
    final projectProvider = context.watch<ProjectProvider>();
    final currentProject = projectProvider.projects.firstWhere(
      (p) => p.id == project.id,
      orElse: () => project,
    );
    final projectChats = chatProvider.chats;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProjectHeader(
            project: currentProject,
            onEditPrompt: () => _showEditPromptDialog(context, currentProject),
          ),
          ChatHistorySection(
            chats: projectChats,
            onChatSelected: (chat) async {
              await chatProvider.switchChat(chat);
              onChatSelected();
            },
          ),
          DocumentListSection(
            project: currentProject,
            onView: (doc) => _viewDocumentContent(context, doc),
          ),
        ],
      ),
    );
  }

  void _showEditPromptDialog(BuildContext context, Project project) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => FullscreenEditor(
          title: '编辑提示词',
          initialContent: project.systemPrompt,
          onSave: (content) async {
            await context.read<ProjectProvider>().updateProject(
                  id: project.id,
                  systemPrompt: content,
                );
          },
          isVoiceEnabled: true,
        ),
      ),
    );
  }

  void _viewDocumentContent(BuildContext context, String docPath) async {
    final fullPath = await context
        .read<ProjectProvider>()
        .pathResolver
        .getDocumentFullPath(docPath);
    final file = File(fullPath);
    if (!await file.exists()) return;

    final content = await file.readAsString();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(docPath.split(Platform.pathSeparator).last),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(content),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}
