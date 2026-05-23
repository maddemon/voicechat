import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../providers/project_provider.dart';
import '../services/diff_service.dart';

class DiffViewerScreen extends StatefulWidget {
  final String projectId;
  final String documentId;
  final String displayName;

  const DiffViewerScreen({
    super.key,
    required this.projectId,
    required this.documentId,
    required this.displayName,
  });

  @override
  State<DiffViewerScreen> createState() => _DiffViewerScreenState();
}

class _DiffViewerScreenState extends State<DiffViewerScreen> {
  final DiffService _diffService = DiffService();

  bool _isLoading = true;
  String? _error;
  List<DiffLine> _diffLines = [];

  @override
  void initState() {
    super.initState();
    _loadDiff();
  }

  Future<void> _loadDiff() async {
    try {
      final projectProvider = context.read<ProjectProvider>();
      final snapshots = await projectProvider.listSnapshots(
          widget.projectId, widget.documentId);
      if (snapshots.isEmpty) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _diffLines = [];
        });
        return;
      }

      final oldContent = await projectProvider.getSnapshot(
        widget.projectId,
        widget.documentId,
        snapshots.last,
      );
      final newContent = await projectProvider.readDocument(
        widget.projectId,
        widget.documentId,
      );

      final result = _diffService.computeDiff(oldContent, newContent);

      if (!mounted) return;
      setState(() {
        _diffLines = result.lines;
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        title: Text('修改: ${widget.displayName}'),
      ),
      body: _buildBody(theme, isDark),
    );
  }

  Widget _buildBody(ThemeData theme, bool isDark) {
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
              onPressed: _loadDiff,
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (_diffLines.isEmpty) {
      return const Center(child: Text('无变更'));
    }

    return ListView.builder(
      itemCount: _diffLines.length,
      itemBuilder: (context, index) {
        final dl = _diffLines[index];
        return _buildDiffLine(dl, theme, isDark);
      },
    );
  }

  Widget _buildDiffLine(DiffLine dl, ThemeData theme, bool isDark) {
    final Color backgroundColor;
    final Color textColor;
    final String prefix;
    final String lineNum;

    switch (dl.type) {
      case DiffType.insert:
        backgroundColor = isDark
            ? Colors.green.withValues(alpha: 0.15)
            : Colors.green.withValues(alpha: 0.1);
        textColor = isDark ? Colors.green.shade300 : Colors.green.shade900;
        prefix = '+';
        lineNum = dl.newLineNum?.toString() ?? '';
        break;
      case DiffType.delete:
        backgroundColor = isDark
            ? Colors.red.withValues(alpha: 0.15)
            : Colors.red.withValues(alpha: 0.1);
        textColor = isDark ? Colors.red.shade300 : Colors.red.shade900;
        prefix = '-';
        lineNum = dl.oldLineNum?.toString() ?? '';
        break;
      case DiffType.equal:
        backgroundColor = Colors.transparent;
        textColor = theme.textTheme.bodySmall?.color?.withValues(alpha: 0.6) ??
            theme.colorScheme.onSurface.withValues(alpha: 0.5);
        prefix = ' ';
        lineNum = dl.newLineNum?.toString() ?? dl.oldLineNum?.toString() ?? '';
        break;
    }

    return Container(
      decoration: BoxDecoration(color: backgroundColor),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 48,
            child: Text(
              lineNum,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: textColor.withValues(alpha: 0.6),
              ),
            ),
          ),
          Container(
            width: 24,
            alignment: Alignment.center,
            child: Text(
              prefix,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              dl.content,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
