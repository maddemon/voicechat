import 'package:flutter/foundation.dart';

class NavigationStackProvider extends ChangeNotifier {
  final List<String> _stack = ['/chat'];

  String get current => _stack.last;
  bool get canGoBack => _stack.length > 1;

  void navigate(String route) {
    if (_stack.last == route) return;
    _stack.add(route);
    notifyListeners();
  }

  String? goBack() {
    if (_stack.length <= 1) return null;
    _stack.removeLast();
    return _stack.last;
  }

  void clearHistory() {
    final current = _stack.last;
    _stack
      ..clear()
      ..add(current);
    notifyListeners();
  }
}
