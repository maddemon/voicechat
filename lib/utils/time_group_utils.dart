String timeGroupKey(DateTime dt) {
  final now = DateTime.now();
  if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
    return '今天';
  }
  final diff = now.difference(dt);
  if (diff.inDays <= 7) return '7天内';
  if (diff.inDays <= 30) return '30天内';
  return '${dt.year}年${dt.month}月';
}

Map<String, List<T>> groupByTime<T>(
  List<T> items,
  DateTime Function(T) timeSelector,
) {
  final grouped = <String, List<T>>{};
  for (final item in items) {
    final key = timeGroupKey(timeSelector(item));
    grouped.putIfAbsent(key, () => []).add(item);
  }
  final orderedKeys = ['今天', '7天内', '30天内'];
  final sorted = <String, List<T>>{};
  for (final key in orderedKeys) {
    if (grouped.containsKey(key)) {
      sorted[key] = grouped[key]!;
    }
  }
  final others = grouped.keys.where((k) => !orderedKeys.contains(k)).toList()
    ..sort((a, b) => b.compareTo(a));
  for (final key in others) {
    sorted[key] = grouped[key]!;
  }
  return sorted;
}
