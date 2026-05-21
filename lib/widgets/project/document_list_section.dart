import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import '../../providers/project_provider.dart';
import '../../domain/models/project.dart';

class DocumentListSection extends StatelessWidget {
  final Project project;
  final Function(String) onView;

  const DocumentListSection({
    super.key,
    required this.project,
    required this.onView,
  });

  Future<void> _uploadDocument(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(type: FileType.any);
    if (result != null && result.files.single.path != null) {
      await context.read<ProjectProvider>().addDocument(
            project.id,
            result.files.single.path!,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('文档',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                )),
            if (!project.isDefault)
              IconButton(
                icon: const Icon(Icons.upload_file),
                tooltip: '上传文档',
                onPressed: () => _uploadDocument(context),
              ),
          ],
        ),
        if (project.documents.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Column(
                children: [
                  Text(
                    '和 AI 聊天时会自动创建和修改文档',
                    style: TextStyle(color: theme.colorScheme.outline),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '试试说：帮我创建一个角色设定文档',
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ...project.documents.map((doc) => ListTile(
                leading: const Icon(Icons.description),
                title: Text(doc.split(Platform.pathSeparator).last),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () => context
                      .read<ProjectProvider>()
                      .removeDocument(project.id, doc),
                ),
                onTap: () => onView(doc),
              )),
      ],
    );
  }
}
