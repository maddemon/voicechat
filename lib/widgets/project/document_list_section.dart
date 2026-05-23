import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import '../../providers/project_provider.dart';
import '../../database/database.dart';
import '../../domain/models/project.dart';
import 'document_list_item.dart';

class DocumentListSection extends StatefulWidget {
  final Project project;
  final Function(String) onView;

  const DocumentListSection({
    super.key,
    required this.project,
    required this.onView,
  });

  @override
  State<DocumentListSection> createState() => _DocumentListSectionState();
}

class _DocumentListSectionState extends State<DocumentListSection> {
  List<DocumentMetaRow> _documentMetas = [];

  @override
  void initState() {
    super.initState();
    _loadDocumentMetas();
  }

  @override
  void didUpdateWidget(covariant DocumentListSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project.documents != widget.project.documents) {
      _loadDocumentMetas();
    }
  }

  Future<void> _loadDocumentMetas() async {
    if (widget.project.documents.isEmpty) {
      if (mounted) setState(() => _documentMetas = []);
      return;
    }
    try {
      final metas = await context
          .read<ProjectProvider>()
          .listDocumentMetas(widget.project.id);
      if (mounted) setState(() => _documentMetas = metas);
    } catch (_) {
      if (mounted) setState(() => _documentMetas = []);
    }
  }

  Future<void> _uploadDocument(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['md', 'txt'],
    );
    if (result != null && result.files.single.path != null && context.mounted) {
      await context.read<ProjectProvider>().addDocument(
            widget.project.id,
            result.files.single.path!,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metaMap = <String, DocumentMetaRow>{};
    for (final meta in _documentMetas) {
      metaMap[meta.id] = meta;
    }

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
            if (!widget.project.isDefault)
              IconButton(
                icon: const Icon(Icons.upload_file),
                tooltip: '上传文档',
                onPressed: () => _uploadDocument(context),
              ),
          ],
        ),
        if (widget.project.documents.isEmpty)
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
          ...widget.project.documents.take(3).map((docId) {
            final meta = metaMap[docId];
            if (meta != null) {
              return DocumentListItem(
                meta: meta,
                projectId: widget.project.id,
                dense: true,
                onTap: () => widget.onView(docId),
                onRefresh: _loadDocumentMetas,
              );
            }
            return ListTile(
              leading: const Icon(Icons.description),
              title: Text(docId, maxLines: 1, overflow: TextOverflow.ellipsis),
              dense: true,
              onTap: () => widget.onView(docId),
            );
          }),
      ],
    );
  }
}
