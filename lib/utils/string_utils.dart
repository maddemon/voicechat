/// 清理无效的 UTF-16 字符
String cleanInvalidUtf16(String input) {
  try {
    return input.replaceAll(
      RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'),
      '',
    );
  } catch (_) {
    return input;
  }
}
