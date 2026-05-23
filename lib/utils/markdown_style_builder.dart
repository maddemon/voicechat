import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

enum MarkdownStyleVariant {
  chat,
  document,
  reasoning,
}

class MarkdownStyleBuilder {
  static final _cache =
      <(Brightness, MarkdownStyleVariant), MarkdownStyleSheet>{};

  static MarkdownStyleSheet build(
    ThemeData theme, {
    MarkdownStyleVariant variant = MarkdownStyleVariant.chat,
  }) {
    final key = (theme.brightness, variant);
    return _cache.putIfAbsent(key, () {
      final isDark = theme.brightness == Brightness.dark;
      switch (variant) {
        case MarkdownStyleVariant.chat:
          return _buildChatStyle(theme, isDark);
        case MarkdownStyleVariant.document:
          return _buildDocumentStyle(theme, isDark);
        case MarkdownStyleVariant.reasoning:
          return _buildReasoningStyle(theme);
      }
    });
  }

  static void clearCache() => _cache.clear();

  static MarkdownStyleSheet _buildChatStyle(ThemeData theme, bool isDark) {
    final baseTextStyle = TextStyle(
      color: theme.colorScheme.onSurface,
      fontSize: 15,
    );
    return _buildBaseStyle(theme, isDark, baseTextStyle).copyWith(
      h1: baseTextStyle.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.bold,
      ),
      h2: baseTextStyle.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
      h3: baseTextStyle.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.bold,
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
      tableCellsPadding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
    );
  }

  static MarkdownStyleSheet _buildDocumentStyle(ThemeData theme, bool isDark) {
    final baseTextStyle = TextStyle(
      color: theme.colorScheme.onSurface,
      fontSize: 15,
      height: 1.6,
    );
    return _buildBaseStyle(theme, isDark, baseTextStyle).copyWith(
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
        backgroundColor: isDark
            ? theme.colorScheme.surfaceContainer
            : theme.colorScheme.surfaceContainerHighest,
      ),
      listIndent: 24,
      tableCellsPadding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
    );
  }

  static MarkdownStyleSheet _buildReasoningStyle(ThemeData theme) {
    final fadedColor = theme.colorScheme.onSurface.withValues(alpha: 0.45);
    return MarkdownStyleSheet.fromTheme(theme).copyWith(
      p: TextStyle(
        fontSize: 13,
        color: fadedColor,
        height: 1.4,
      ),
      code: TextStyle(
        fontSize: 12,
        fontFamily: 'monospace',
        color: fadedColor,
        backgroundColor:
            theme.colorScheme.surfaceContainer.withValues(alpha: 0.5),
      ),
      h1: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.bold,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
      ),
      h2: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
      ),
      h3: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.bold,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
      ),
      blockquote: TextStyle(
        fontSize: 13,
        fontStyle: FontStyle.italic,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
      ),
      listBullet: TextStyle(color: fadedColor),
    );
  }

  static MarkdownStyleSheet _buildBaseStyle(
    ThemeData theme,
    bool isDark,
    TextStyle baseTextStyle,
  ) {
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
      code: baseTextStyle.copyWith(
        fontFamily: 'monospace',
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
      tableColumnWidth: const IntrinsicColumnWidth(),
      tableScrollbarThumbVisibility: true,
    );
  }
}
