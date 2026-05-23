import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../providers/project_provider.dart';
import '../widgets/markdown_viewer.dart';

class DocumentViewerScreen extends StatefulWidget {
  final String projectId;
  final String documentId;

  const DocumentViewerScreen({
    super.key,
    required this.projectId,
    required this.documentId,
  });

  @override
  State<DocumentViewerScreen> createState() => _DocumentViewerScreenState();
}

class _DocumentViewerScreenState extends State<DocumentViewerScreen> {
  bool _isLoading = true;
  String? _error;
  String? _displayName;
  String _content = '';

  final _viewerKey = GlobalKey<MarkdownViewerState>();

  @override
  void initState() {
    super.initState();
    _loadContent();
    context.read<ProjectProvider>().onDocumentChanged = _onDocumentChanged;
  }

  void _onDocumentChanged() {
    if (mounted) _loadContent();
  }

  Future<void> _loadContent() async {
    try {
      final projectProvider = context.read<ProjectProvider>();
      final contentFuture =
          projectProvider.readDocument(widget.projectId, widget.documentId);
      final displayNameFuture =
          projectProvider.getDisplayName(widget.documentId);
      final results = await Future.wait([contentFuture, displayNameFuture]);
      if (!mounted) return;
      setState(() {
        _content = results[0];
        _displayName = results[1];
        _isLoading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewerState = _viewerKey.currentState;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: Text(_displayName ?? widget.documentId),
        actions: [
          if (viewerState != null) ...viewerState.buildAppBarActions(),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('加载失败: $_error'),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadContent,
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    return MarkdownViewer(
      key: _viewerKey,
      data: _content,
      editable: true,
      onSaved: (newContent) async {
        try {
          await context.read<ProjectProvider>().updateDocument(
                widget.projectId,
                widget.documentId,
                newContent,
              );
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('文档已保存')),
          );
        } catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('保存失败: $e')),
          );
        }
      },
    );
  }
}
