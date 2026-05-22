import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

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

  MarkdownStyleSheet _buildMarkdownStyle(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final baseTextStyle = TextStyle(
      color: isDark ? theme.colorScheme.onSurface : theme.colorScheme.onSurface,
      fontSize: 15.0,
      height: 1.6,
    );
    final codeBackground = isDark
        ? theme.colorScheme.surfaceContainer
        : theme.colorScheme.surfaceContainerHighest;
    final blockquoteBorderColor = isDark
        ? theme.colorScheme.primary.withValues(alpha: 0.5)
        : theme.colorScheme.primary.withValues(alpha: 0.3);
    final blockquoteBackground = isDark
        ? theme.colorScheme.surfaceContainer.withValues(alpha: 0.5)
        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5);
    final horizontalRuleColor = isDark
        ? theme.colorScheme.outline.withValues(alpha: 0.3)
        : theme.dividerColor.withValues(alpha: 0.5);
    final tableBorderColor = isDark
        ? theme.colorScheme.outline.withValues(alpha: 0.2)
        : theme.dividerColor.withValues(alpha: 0.3);

    return MarkdownStyleSheet.fromTheme(theme).copyWith(
      p: baseTextStyle,
      h1: baseTextStyle.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.bold,
        height: 1.4,
      ),
      h2: baseTextStyle.copyWith(
        fontSize: 21,
        fontWeight: FontWeight.bold,
        height: 1.4,
      ),
      h3: baseTextStyle.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        height: 1.4,
      ),
      h4: baseTextStyle.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.bold,
      ),
      h5: baseTextStyle.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.bold,
      ),
      h6: baseTextStyle.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.bold,
      ),
      code: baseTextStyle.copyWith(
        fontFamily: 'monospace',
        fontSize: 13,
        backgroundColor: codeBackground,
      ),
      codeblockDecoration: BoxDecoration(
        color: codeBackground,
        borderRadius: BorderRadius.circular(8),
        border: isDark
            ? Border.all(
                color: theme.colorScheme.outline.withValues(alpha: 0.2),
              )
            : null,
      ),
      blockquote: baseTextStyle.copyWith(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
        fontStyle: FontStyle.italic,
      ),
      blockquoteDecoration: BoxDecoration(
        color: blockquoteBackground,
        borderRadius: BorderRadius.circular(4),
        border: Border(
          left: BorderSide(
            color: blockquoteBorderColor,
            width: 3,
          ),
        ),
      ),
      listBullet: baseTextStyle,
      listIndent: 24,
      a: baseTextStyle.copyWith(
        color: theme.colorScheme.primary,
        decoration: TextDecoration.underline,
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: horizontalRuleColor,
            width: 1,
          ),
        ),
      ),
      tableHead: baseTextStyle.copyWith(
        fontWeight: FontWeight.bold,
      ),
      tableBorder: TableBorder.all(
        color: tableBorderColor,
        width: 1,
      ),
      tableCellsPadding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isPreview) {
      final markdownStyle = _buildMarkdownStyle(theme);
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
