import 'dart:async';

import 'package:flutter/widgets.dart';

mixin AutoSaveMixin<T extends StatefulWidget> on State<T> {
  Timer? _saveDebounce;

  void scheduleAutoSave({Duration delay = const Duration(milliseconds: 500)}) {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(delay, doSave);
  }

  Future<void> doSave();

  void cancelAutoSave() {
    _saveDebounce?.cancel();
    _saveDebounce = null;
  }

  @override
  void dispose() {
    cancelAutoSave();
    super.dispose();
  }
}
