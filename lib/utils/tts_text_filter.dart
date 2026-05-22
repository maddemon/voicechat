class _TagPair {
  final String open;
  final String close;
  const _TagPair(this.open, this.close);
}

class TtsTextFilter {
  static const _nonContentTags = <_TagPair>[
    _TagPair('<huma>', '</huma>'),
    _TagPair('huma>', '</huma>'),
    _TagPair('huma>', 'huma>'),
    _TagPair('<think>', '</think>'),
    _TagPair('<tool_call>', '完毕'),
  ];

  static String filterForTts(String text) {
    if (text.isEmpty) return '';
    var result = text;
    for (final tag in _nonContentTags) {
      result = _removeTagAndContent(result, tag.open, tag.close);
    }
    result = result.replaceAll(RegExp(r'<huma[^>]*>'), '');
    result = result.replaceAll(RegExp(r'</huma>'), '');
    result = _removeCodeBlocks(result);
    result = _removeInlineCode(result);
    result = _removeTables(result);
    return result.trim();
  }

  static String _removeCodeBlocks(String text) {
    return text.replaceAll(RegExp(r'```[\s\S]*?```'), '');
  }

  static String _removeInlineCode(String text) {
    return text.replaceAll(RegExp(r'`[^`]+`'), '');
  }

  static String _removeTables(String text) {
    var result = text;
    result = result.replaceAll(
      RegExp(r'(\|[^\n]+\|\n)+'),
      '',
    );
    result = result.replaceAll(RegExp(r'\|[^\n]+\|'), '');
    return result;
  }

  static String _removeTagAndContent(String text, String open, String close) {
    final openEscaped = RegExp.escape(open);
    final closeEscaped = RegExp.escape(close);
    final regex = RegExp('$openEscaped.*?$closeEscaped', dotAll: true);
    return text.replaceAll(regex, '');
  }

  static bool containsNonContentTags(String text) {
    if (text.isEmpty) return false;
    for (final tag in _nonContentTags) {
      if (text.contains(tag.open)) return true;
    }
    if (text.contains(RegExp(r'<huma[^>]*>'))) return true;
    return false;
  }
}
