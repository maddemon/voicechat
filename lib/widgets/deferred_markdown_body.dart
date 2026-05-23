import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

class DeferredMarkdownBody extends StatelessWidget {
  final String data;
  final MarkdownStyleSheet styleSheet;
  final bool selectable;

  const DeferredMarkdownBody({
    super.key,
    required this.data,
    required this.styleSheet,
    this.selectable = false,
  });

  @override
  Widget build(BuildContext context) {
    return MarkdownBody(
      data: data,
      styleSheet: styleSheet,
      selectable: selectable,
    );
  }
}
