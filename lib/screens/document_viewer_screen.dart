import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:go_router/go_router.dart';

import '../injection.dart';
import '../services/document_service.dart';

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
  final DocumentService _documentService = getIt<DocumentService>();
  TextEditingController? _controller;
  bool _isEdited = false;
  bool _isPreviewMode = true;
  bool _isLoading = true;
  String? _error;
  String? _displayName;

  @override
  void initState() {
    super.initState();
    _loadContent();
    _documentService.onDocumentChanged = _onDocumentChanged;
  }

  void _onDocumentChanged() {
    if (mounted) {
      _loadContent();
    }
  }

  Future<void> _loadContent() async {
    try {
      final contentFuture =
          _documentService.readDocument(widget.projectId, widget.documentId);
      final displayNameFuture =
          _documentService.getDisplayName(widget.documentId);
      final results = await Future.wait([contentFuture, displayNameFuture]);
      if (!mounted) return;
      final content = results[0];
      _displayName = results[1];
      final controller = TextEditingController(text: content);
      _controller = controller;
      controller.addListener(() {
        final edited = controller.text != content;
        if (edited != _isEdited) setState(() => _isEdited = edited);
      });
      setState(() {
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
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  String get _displayTitle {
    return _displayName ?? widget.documentId;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/chat'),
        ),
        title: Text(_displayTitle),
        actions: [
          if (!_isLoading)
            IconButton(
              icon: Icon(_isPreviewMode ? Icons.edit : Icons.visibility),
              tooltip: _isPreviewMode ? '编辑' : '预览',
              onPressed: () => setState(() => _isPreviewMode = !_isPreviewMode),
            ),
          if (_isEdited && !_isPreviewMode)
            IconButton(
              icon: const Icon(Icons.save),
              onPressed: _saveDocument,
              tooltip: '保存',
            ),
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
    final ctrl = _controller!;
    return _isPreviewMode
        ? Padding(
            padding: const EdgeInsets.all(16.0),
            child: Markdown(
              data: ctrl.text,
              selectable: true,
            ),
          )
        : Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: ctrl,
              maxLines: null,
              expands: true,
              decoration: const InputDecoration(
                border: InputBorder.none,
              ),
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 14.0,
              ),
            ),
          );
  }

  Future<void> _saveDocument() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    try {
      await _documentService.updateDocument(
        widget.projectId,
        widget.documentId,
        ctrl.text,
      );
      if (!mounted) return;
      setState(() => _isEdited = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('文档已保存')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败: $e')),
      );
    }
  }
}
