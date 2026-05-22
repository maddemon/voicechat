import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../domain/models/project.dart';
import '../providers/chat_provider.dart';
import '../providers/project_provider.dart';
import '../screens/project_detail_screen.dart';
import 'project/project_header.dart';
import 'project/document_list_section.dart';
import 'project/chat_history_section.dart';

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
            onEditProject: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (ctx) =>
                    ProjectDetailScreen(project: currentProject),
              ),
            ),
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
            onView: (docId) => _viewDocumentContent(context, docId),
          ),
        ],
      ),
    );
  }

  void _viewDocumentContent(BuildContext context, String docId) {
    final projectProvider = context.read<ProjectProvider>();
    context.push(
      '/document-viewer?projectId=${Uri.encodeComponent(projectProvider.currentProject.id)}&documentId=${Uri.encodeComponent(docId)}',
    );
  }
}
