class MarkdownSanitizer {
  MarkdownSanitizer._();

  static String sanitize(String text) {
    if (text.isEmpty) return text;

    var result = text;

    result = _cleanInvalidUtf16(result);
    result = _sanitizeInlineCode(result);
    result = _sanitizeCodeBlock(result);
    result = _sanitizeBold(result);
    result = _sanitizeItalic(result);
    result = _sanitizeStrikethrough(result);
    result = _sanitizeLink(result);

    return result;
  }

  static String _cleanInvalidUtf16(String input) {
    try {
      return input.replaceAll(
        RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'),
        '',
      );
    } catch (_) {
      return input;
    }
  }

  static String _sanitizeInlineCode(String text) {
    final matches = RegExp(r'`[^`]*').allMatches(text);
    var count = 0;
    for (final match in matches) {
      final preceding = text.substring(0, match.start);
      final backticks = RegExp(r'`').allMatches(preceding).length;
      if (backticks % 2 == 0) {
        count++;
      }
    }
    if (count % 2 != 0) {
      text = '$text`';
    }
    return text;
  }

  static String _sanitizeCodeBlock(String text) {
    final fenceMatches = RegExp(r'```').allMatches(text);
    if (fenceMatches.length % 2 != 0) {
      text = '$text\n```';
    }
    return text;
  }

  static String _sanitizeBold(String text) {
    final matches = RegExp(r'\*\*[^*]*').allMatches(text);
    var count = 0;
    for (final match in matches) {
      final preceding = text.substring(0, match.start);
      final doubleStars = RegExp(r'\*\*').allMatches(preceding).length;
      if (doubleStars % 2 == 0) {
        count++;
      }
    }
    if (count % 2 != 0) {
      text = '$text**';
    }

    final matches2 = RegExp(r'__[^_]*').allMatches(text);
    var count2 = 0;
    for (final match in matches2) {
      final preceding = text.substring(0, match.start);
      final doubleUnderscores = RegExp(r'__').allMatches(preceding).length;
      if (doubleUnderscores % 2 == 0) {
        count2++;
      }
    }
    if (count2 % 2 != 0) {
      text = '${text}__';
    }

    return text;
  }

  static String _sanitizeItalic(String text) {
    final matches = RegExp(r'(?<!\*)\*(?!\*)[^*]*').allMatches(text);
    var count = 0;
    for (final match in matches) {
      final preceding = text.substring(0, match.start);
      final singleStars =
          RegExp(r'(?<!\*)\*(?!\*)').allMatches(preceding).length;
      if (singleStars % 2 == 0) {
        count++;
      }
    }
    if (count % 2 != 0) {
      text = '$text*';
    }

    final matches2 = RegExp(r'(?<!_)_(?!_)[^_]*').allMatches(text);
    var count2 = 0;
    for (final match in matches2) {
      final preceding = text.substring(0, match.start);
      final singleUnderscores =
          RegExp(r'(?<!_)_(?!_)').allMatches(preceding).length;
      if (singleUnderscores % 2 == 0) {
        count2++;
      }
    }
    if (count2 % 2 != 0) {
      text = '${text}_';
    }

    return text;
  }

  static String _sanitizeStrikethrough(String text) {
    final matches = RegExp(r'~~[^~]*').allMatches(text);
    var count = 0;
    for (final match in matches) {
      final preceding = text.substring(0, match.start);
      final tildes = RegExp(r'~~').allMatches(preceding).length;
      if (tildes % 2 == 0) {
        count++;
      }
    }
    if (count % 2 != 0) {
      text = '$text~~';
    }
    return text;
  }

  static String _sanitizeLink(String text) {
    final bracketMatches = RegExp(r'\[').allMatches(text).length;
    final closeBracketMatches = RegExp(r'(?<!\\)\]').allMatches(text).length;
    if (bracketMatches > closeBracketMatches) {
      text = '$text]';
    }

    final parenMatches = RegExp(r'(?<!\\)\]\(').allMatches(text).length;
    final closeParenMatches = RegExp(r'(?<!\\)\)').allMatches(text).length;
    if (parenMatches > closeParenMatches) {
      text = '$text)';
    }

    return text;
  }
}
