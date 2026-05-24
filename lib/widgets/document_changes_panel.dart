import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../domain/models/message.dart';
import '../../providers/project_provider.dart';

class DocumentChangesPanel extends StatelessWidget {
  final List<DocumentChange> documentChanges;

  const DocumentChangesPanel({
    super.key,
    required this.documentChanges,
  });

  @override
  Widget build(BuildContext context) {
    if (documentChanges.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final projectId = context.read<ProjectProvider>().currentProject.id;

    final merged = <String, DocumentChange>{};
    for (final dc in documentChanges) {
      merged[dc.documentId] = dc;
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: merged.values.map((dc) {
          return _DocumentChangeItem(
            documentChange: dc,
            projectId: projectId,
            theme: theme,
          );
        }).toList(),
      ),
    );
  }
}

class _DocumentChangeItem extends StatelessWidget {
  final DocumentChange documentChange;
  final String projectId;
  final ThemeData theme;

  const _DocumentChangeItem({
    required this.documentChange,
    required this.projectId,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final dc = documentChange;

    return Container(
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              context.push(
                '/document-viewer?projectId=${Uri.encodeComponent(projectId)}&documentId=${Uri.encodeComponent(dc.documentId)}',
              );
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(
                dc.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),
          const Spacer(),
          if (dc.added > 0)
            Text(
              '+${dc.added}',
              style: TextStyle(
                fontSize: 12,
                color: Colors.green.shade600,
              ),
            ),
          if (dc.removed > 0) ...[
            if (dc.added > 0) const SizedBox(width: 4),
            Text(
              '-${dc.removed}',
              style: TextStyle(
                fontSize: 12,
                color: Colors.red.shade600,
              ),
            ),
          ],
          const SizedBox(width: 4),
          SizedBox(
            height: 28,
            child: TextButton(
              onPressed: () {
                context.push(
                  '/diff-viewer?projectId=${Uri.encodeComponent(projectId)}&documentId=${Uri.encodeComponent(dc.documentId)}&displayName=${Uri.encodeComponent(dc.displayName)}',
                );
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('查看变更'),
            ),
          ),
        ],
      ),
    );
  }
}
