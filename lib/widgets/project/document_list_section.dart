import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import '../../providers/project_provider.dart';
import '../../domain/models/project.dart';
import 'fullscreen_editor.dart';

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

  void _showCreateDocumentDialog(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => FullscreenEditor(
          title: '新建文档',
          initialContent: '',
          onSave: (content) async {
            // TODO: Implement actual document creation logic
            // For now, we'll just show a snackbar
            if (ctx.mounted) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('文档创建功能待实现')),
              );
            }
          },
          isVoiceEnabled: true,
        ),
      ),
    );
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
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.upload_file),
                  tooltip: '上传文档',
                  onPressed: () => _uploadDocument(context),
                ),
                IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: '新建文档',
                  onPressed: () => _showCreateDocumentDialog(context),
                ),
              ],
            ),
          ],
        ),
        if (project.documents.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text('暂无文档',
                  style: TextStyle(color: theme.colorScheme.outline)),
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
