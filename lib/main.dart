import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'injection.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 初始化依赖注入
  await configureDependencies();

  if (kDebugMode) {
    _FrameMonitor().attach();
  }

  runApp(const VoiceChatAppWithProviders());
}

class _FrameMonitor {
  int _totalFrames = 0;
  int _jankFrames = 0; // >16ms
  int _bigJankFrames = 0; // >32ms
  double _totalBuildMs = 0;
  double _worstBuildMs = 0;
  static const _reportInterval = 60;

  void attach() {
    FlutterError.onError = FlutterError.onError;
    WidgetsBinding.instance.addTimingsCallback(_onFrameTimings);
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      final totalMs = t.totalSpan.inMicroseconds / 1000.0;

      _totalFrames++;
      _totalBuildMs += totalMs;
      if (totalMs > _worstBuildMs) _worstBuildMs = totalMs;
      if (totalMs > 16) _jankFrames++;
      if (totalMs > 32) _bigJankFrames++;

      if (_totalFrames % _reportInterval == 0) {
        final avgMs = _totalBuildMs / _totalFrames;
        debugPrint(
          '[FrameMonitor] frames=$_totalFrames jank=$_jankFrames '
          'bigJank=$_bigJankFrames avg=${avgMs.toStringAsFixed(1)}ms '
          'worst=${_worstBuildMs.toStringAsFixed(1)}ms',
        );
        _jankFrames = 0;
        _bigJankFrames = 0;
        _totalBuildMs = 0;
        _worstBuildMs = 0;
        _totalFrames = 0;
      }
    }
  }
}

class VoiceChatAppWithProviders extends StatelessWidget {
  const VoiceChatAppWithProviders({super.key});

  @override
  Widget build(BuildContext context) {
    return InjectedProviders(
      child: VoiceChatApp(),
    );
  }
}
