import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../database/daos/document_meta_dao.dart';
import '../services/document_service.dart';
import '../injection.dart';

class DocumentDrawer extends StatefulWidget {
  final String projectId;

  const DocumentDrawer({super.key, required this.projectId});

  @override
  State<DocumentDrawer> createState() => _DocumentDrawerState();
}

class _DocumentDrawerState extends State<DocumentDrawer> {
  final DocumentService _documentService = getIt<DocumentService>();
  final DocumentMetaDao _documentMetaDao = getIt<DocumentMetaDao>();
  final TextEditingController _searchController = TextEditingController();
  List<String> _documents = [];
  List<dynamic> _searchResults = [];
  bool _isLoading = true;
  Timer? _debounce;
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _loadDocuments();
    _documentService.onDocumentChanged = _onDocumentChanged;
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    if (getIt.isRegistered<DocumentService>()) {
      final ds = getIt<DocumentService>();
      if (ds.onDocumentChanged == _onDocumentChanged) {
        ds.onDocumentChanged = null;
      }
    }
    super.dispose();
  }

  void _onDocumentChanged() {
    if (mounted) _loadDocuments();
  }

  Future<void> _loadDocuments() async {
    setState(() => _isLoading = true);
    try {
      final docs = await _documentService.listDocuments(widget.projectId);
      if (mounted) {
        setState(() {
          _documents = docs;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      setState(() => _isSearching = true);
      try {
        final results = await _documentMetaDao.searchByProjectId(
            widget.projectId, query.trim());
        if (mounted) {
          setState(() {
            _searchResults = results;
            _isSearching = false;
          });
        }
      } catch (e) {
        if (mounted) setState(() => _isSearching = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: Column(
        children: [
          AppBar(
            title: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: const InputDecoration(
                hintText: '搜索文档...',
                border: InputBorder.none,
              ),
            ),
          ),
          Expanded(
            child: _buildBody(),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isSearching || _isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_searchController.text.trim().isNotEmpty) {
      if (_searchResults.isEmpty) {
        return const Center(child: Text('未找到匹配的文档'));
      }
      return RefreshIndicator(
        onRefresh: _loadDocuments,
        child: ListView.builder(
          itemCount: _searchResults.length,
          itemBuilder: (context, index) {
            final meta = _searchResults[index];
            return _buildDocumentTile(context, meta.filename);
          },
        ),
      );
    }

    if (_documents.isEmpty) {
      return const Center(
        child: Text('暂无文档\nAI 可以通过对话创建文档'),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadDocuments,
      child: ListView.builder(
        itemCount: _documents.length,
        itemBuilder: (context, index) {
          final filename = _documents[index];
          return _buildDocumentTile(context, filename);
        },
      ),
    );
  }

  Widget _buildDocumentTile(BuildContext context, String filename) {
    return ListTile(
      leading: const Icon(Icons.description),
      title: Text(filename),
      onTap: () => _openDocument(context, filename),
      onLongPress: () => _showVersionHistory(context, filename),
      trailing: PopupMenuButton<String>(
        onSelected: (action) {
          if (action == 'delete') {
            _deleteDocument(filename);
          } else if (action == 'versions') {
            _showVersionHistory(context, filename);
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem(
            value: 'versions',
            child: Text('版本历史'),
          ),
          const PopupMenuItem(
            value: 'delete',
            child: Text('删除'),
          ),
        ],
      ),
    );
  }

  Future<void> _openDocument(BuildContext context, String filename) async {
    try {
      final content =
          await _documentService.readDocument(widget.projectId, filename);
      if (!mounted) return;
      Navigator.of(context).pop();
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => _DocumentViewer(
            filename: filename,
            content: content,
            projectId: widget.projectId,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('打开文档失败: $e')),
      );
    }
  }

  Future<void> _showVersionHistory(
    BuildContext context,
    String filename,
  ) async {
    try {
      final snapshots =
          await _documentService.listSnapshots(widget.projectId, filename);
      if (!mounted) return;
      showModalBottomSheet(
        context: context,
        builder: (ctx) => ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                '$filename 版本历史',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (snapshots.isEmpty) const ListTile(title: Text('暂无历史版本')),
            for (final ts in snapshots.reversed)
              ListTile(
                leading: const Icon(Icons.history),
                title: Text(_formatTimestamp(ts)),
                onTap: () async {
                  final content = await _documentService.getSnapshot(
                    widget.projectId,
                    filename,
                    ts,
                  );
                  if (!mounted) return;
                  Navigator.of(ctx).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => _DocumentViewer(
                        filename: '$filename (版本 $ts)',
                        content: content,
                        projectId: widget.projectId,
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('获取版本历史失败: $e')),
      );
    }
  }

  Future<void> _deleteDocument(String filename) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除'),
        content: Text('确定删除文档 $filename 吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _documentService.deleteDocument(widget.projectId, filename);
      _loadDocuments();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('删除失败: $e')),
      );
    }
  }

  String _formatTimestamp(String ts) {
    try {
      final ms = int.parse(ts);
      final dt = DateTime.fromMillisecondsSinceEpoch(ms);
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return ts;
    }
  }
}

class _DocumentViewer extends StatefulWidget {
  final String filename;
  final String content;
  final String projectId;

  const _DocumentViewer({
    required this.filename,
    required this.content,
    required this.projectId,
  });

  @override
  State<_DocumentViewer> createState() => _DocumentViewerState();
}

class _DocumentViewerState extends State<_DocumentViewer> {
  late TextEditingController _controller;
  bool _isEdited = false;
  bool _isPreviewMode = true;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.content);
    _controller.addListener(() {
      final edited = _controller.text != widget.content;
      if (edited != _isEdited) setState(() => _isEdited = edited);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.filename),
        actions: [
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
      body: _isPreviewMode
          ? Padding(
              padding: const EdgeInsets.all(16.0),
              child: Markdown(
                data: _controller.text,
                selectable: true,
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: TextField(
                controller: _controller,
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
            ),
    );
  }

  Future<void> _saveDocument() async {
    try {
      final docService = getIt<DocumentService>();
      await docService.updateDocument(
        widget.projectId,
        widget.filename,
        _controller.text,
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
