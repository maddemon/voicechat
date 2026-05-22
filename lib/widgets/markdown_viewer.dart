import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../utils/markdown_style_builder.dart';

class MarkdownViewer extends StatefulWidget {
  final String data;
  final bool editable;
  final ValueChanged<String>? onSaved;
  final bool initiallyPreview;

  const MarkdownViewer({
    super.key,
    required this.data,
    this.editable = false,
    this.onSaved,
    this.initiallyPreview = true,
  });

  @override
  State<MarkdownViewer> createState() => MarkdownViewerState();
}

class MarkdownViewerState extends State<MarkdownViewer> {
  late TextEditingController _controller;
  bool _isPreview = true;
  bool _isEdited = false;
  late String _originalContent;
  final ScrollController _scrollController = ScrollController();

  bool get isPreview => _isPreview;
  bool get isEdited => _isEdited;

  @override
  void initState() {
    super.initState();
    _originalContent = widget.data;
    _controller = TextEditingController(text: widget.data);
    _isPreview = widget.initiallyPreview;
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    final edited = _controller.text != _originalContent;
    if (edited != _isEdited) setState(() => _isEdited = edited);
  }

  @override
  void didUpdateWidget(MarkdownViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) {
      _originalContent = widget.data;
      _controller.removeListener(_onTextChanged);
      _controller.text = widget.data;
      _controller.addListener(_onTextChanged);
      _isEdited = false;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void toggleMode() {
    setState(() => _isPreview = !_isPreview);
  }

  void save() {
    if (widget.onSaved != null) {
      widget.onSaved!(_controller.text);
      setState(() {
        _originalContent = _controller.text;
        _isEdited = false;
      });
    }
  }

  List<Widget> buildAppBarActions() {
    return [
      if (widget.editable)
        IconButton(
          icon: Icon(_isPreview ? Icons.edit : Icons.visibility),
          tooltip: _isPreview ? '编辑' : '预览',
          onPressed: toggleMode,
        ),
      if (widget.editable && _isEdited && !_isPreview)
        IconButton(
          icon: const Icon(Icons.save),
          tooltip: '保存',
          onPressed: save,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isPreview) {
      final markdownStyle = MarkdownStyleBuilder.build(
        theme,
        variant: MarkdownStyleVariant.document,
      );
      return Scrollbar(
        controller: _scrollController,
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(
            horizontal: 16.0,
            vertical: 12.0,
          ),
          child: MarkdownBody(
            data: _controller.text,
            styleSheet: markdownStyle,
            selectable: true,
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: TextField(
        controller: _controller,
        maxLines: null,
        expands: true,
        decoration: const InputDecoration(
          border: InputBorder.none,
        ),
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 14.0,
          color: theme.colorScheme.onSurface,
        ),
      ),
    );
  }
}
