import 'package:flutter/foundation.dart';

class InputContentMerger {
  String? _pendingInputText;

  String? get pendingInputText => _pendingInputText;

  String merge(String? previous, String current) {
    if (previous == null || previous.trim().isEmpty) {
      return current.trim();
    }
    if (current.trim().isEmpty) {
      return previous.trim();
    }

    final prev = previous.trim();
    final curr = current.trim();

    final overlap = _findLongestOverlap(prev, curr);
    if (overlap.length > 1) {
      final merged = '$prev${curr.substring(overlap.length)}';
      debugPrint('[InputMerger] 重叠合并: overlap="$overlap", result="$merged"');
      return merged;
    }

    final merged = '$prev $curr';
    debugPrint('[InputMerger] 空格连接: result="$merged"');
    return merged;
  }

  String _findLongestOverlap(String a, String b) {
    int maxLen = 0;
    final maxCheck = a.length < b.length ? a.length : b.length;

    for (int len = 1; len <= maxCheck; len++) {
      final suffix = a.substring(a.length - len);
      final prefix = b.substring(0, len);
      if (suffix == prefix) {
        maxLen = len;
      }
    }

    if (maxLen > 0) {
      return a.substring(a.length - maxLen);
    }
    return '';
  }

  void setPending(String text) {
    _pendingInputText = text;
    debugPrint('[InputMerger] 设置待合并输入: "$text"');
  }

  void clearPending() {
    _pendingInputText = null;
  }

  bool get hasPending =>
      _pendingInputText != null && _pendingInputText!.trim().isNotEmpty;
}
