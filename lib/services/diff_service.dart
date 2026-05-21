enum DiffType { equal, insert, delete }

class DiffLine {
  final DiffType type;
  final String content;
  final int? oldLineNum;
  final int? newLineNum;

  const DiffLine({
    required this.type,
    required this.content,
    this.oldLineNum,
    this.newLineNum,
  });
}

class DiffResult {
  final List<DiffLine> lines;
  final int added;
  final int removed;
  final String summary;

  const DiffResult({
    required this.lines,
    required this.added,
    required this.removed,
    required this.summary,
  });
}

class DiffService {
  DiffResult computeDiff(String oldText, String newText) {
    final oldLines = oldText.isEmpty ? <String>[] : oldText.split('\n');
    final newLines = newText.isEmpty ? <String>[] : newText.split('\n');

    final lcs = _computeLCS(oldLines, newLines);
    final diffLines = _buildDiffLines(oldLines, newLines, lcs);

    int added = 0;
    int removed = 0;
    for (final dl in diffLines) {
      if (dl.type == DiffType.insert) added++;
      if (dl.type == DiffType.delete) removed++;
    }

    final summary = _summarizeDiff(added, removed, diffLines);

    return DiffResult(
      lines: diffLines,
      added: added,
      removed: removed,
      summary: summary,
    );
  }

  String formatDiffForDisplay(List<DiffLine> diffLines) {
    final buffer = StringBuffer();
    for (final dl in diffLines) {
      final prefix = switch (dl.type) {
        DiffType.equal => ' ',
        DiffType.insert => '+',
        DiffType.delete => '-',
      };
      buffer.writeln('$prefix ${dl.content}');
    }
    return buffer.toString();
  }

  String _summarizeDiff(int added, int removed, List<DiffLine> diffLines) {
    if (added == 0 && removed == 0) return '无变更';

    final parts = <String>[];
    if (added > 0) parts.add('添加 $added 行');
    if (removed > 0) parts.add('删除 $removed 行');

    final insertSections = <String>[];
    final deleteSections = <String>[];
    String? currentSection;

    for (final dl in diffLines) {
      if (dl.type == DiffType.insert || dl.type == DiffType.delete) {
        final section = _extractSection(dl.content);
        if (section != null && section != currentSection) {
          currentSection = section;
          if (dl.type == DiffType.insert && !insertSections.contains(section)) {
            insertSections.add(section);
          }
          if (dl.type == DiffType.delete && !deleteSections.contains(section)) {
            deleteSections.add(section);
          }
        }
      } else {
        currentSection = null;
      }
    }

    if (insertSections.isNotEmpty) {
      parts.add('新增了${insertSections.join("、")}相关内容');
    }
    if (deleteSections.isNotEmpty) {
      parts.add('修改了${deleteSections.join("、")}相关内容');
    }

    return parts.join('，');
  }

  String? _extractSection(String line) {
    final headerMatch = RegExp(r'^#+\s+(.+)').firstMatch(line);
    if (headerMatch != null) return headerMatch.group(1)?.trim();
    return null;
  }

  List<_LCSMatch> _computeLCS(List<String> oldLines, List<String> newLines) {
    final m = oldLines.length;
    final n = newLines.length;
    if (m == 0 || n == 0) return [];

    final dp = List.generate(m + 1, (_) => List.filled(n + 1, 0));

    for (var i = 1; i <= m; i++) {
      for (var j = 1; j <= n; j++) {
        if (oldLines[i - 1] == newLines[j - 1]) {
          dp[i][j] = dp[i - 1][j - 1] + 1;
        } else {
          dp[i][j] = dp[i - 1][j] > dp[i][j - 1] ? dp[i - 1][j] : dp[i][j - 1];
        }
      }
    }

    final matches = <_LCSMatch>[];
    var i = m;
    var j = n;
    while (i > 0 && j > 0) {
      if (oldLines[i - 1] == newLines[j - 1]) {
        matches.add(_LCSMatch(i - 1, j - 1));
        i--;
        j--;
      } else if (dp[i - 1][j] > dp[i][j - 1]) {
        i--;
      } else {
        j--;
      }
    }

    return matches.reversed.toList();
  }

  List<DiffLine> _buildDiffLines(
    List<String> oldLines,
    List<String> newLines,
    List<_LCSMatch> matches,
  ) {
    final result = <DiffLine>[];
    var oldIdx = 0;
    var newIdx = 0;

    for (final match in matches) {
      while (oldIdx < match.oldIdx) {
        result.add(DiffLine(
          type: DiffType.delete,
          content: oldLines[oldIdx],
          oldLineNum: oldIdx + 1,
        ));
        oldIdx++;
      }
      while (newIdx < match.newIdx) {
        result.add(DiffLine(
          type: DiffType.insert,
          content: newLines[newIdx],
          newLineNum: newIdx + 1,
        ));
        newIdx++;
      }
      result.add(DiffLine(
        type: DiffType.equal,
        content: oldLines[match.oldIdx],
        oldLineNum: match.oldIdx + 1,
        newLineNum: match.newIdx + 1,
      ));
      oldIdx = match.oldIdx + 1;
      newIdx = match.newIdx + 1;
    }

    while (oldIdx < oldLines.length) {
      result.add(DiffLine(
        type: DiffType.delete,
        content: oldLines[oldIdx],
        oldLineNum: oldIdx + 1,
      ));
      oldIdx++;
    }
    while (newIdx < newLines.length) {
      result.add(DiffLine(
        type: DiffType.insert,
        content: newLines[newIdx],
        newLineNum: newIdx + 1,
      ));
      newIdx++;
    }

    return result;
  }
}

class _LCSMatch {
  final int oldIdx;
  final int newIdx;
  const _LCSMatch(this.oldIdx, this.newIdx);
}
