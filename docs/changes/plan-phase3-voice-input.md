# Phase 3：语音输入交互改造

**依赖**：独立，但问题6、问题7 依赖问题2 的代码结构
**涉及问题**：问题2（默认语音输入 + 键盘切换）、问题6（长按文本区切换语音）、问题7（波形动画 + 上划取消）

---

## 2. 默认语音输入 + 键盘切换

### 现状
`_VoiceComposer` 始终显示文本输入框，麦克风按钮是长按录音。

### 改动文件
`lib/screens/chat_screen.dart`（）

### 实现方案
在 `_VoiceComposerState` 中引入 `_isVoiceMode` 状态，默认 `true`。

#### 语音模式（默认）
```
┌──────────────────────────────────────┐
│                                      │
│    ┌──────────────────────────┐      │
│    │      🎤 按住说话         │      │  ← 大号圆角按钮，绿色渐变背景
│    └──────────────────────────┘      │
│                            [⌨️]    │  ← 切换到文本模式
│                                      │
└──────────────────────────────────────┘
```

交互：
- 手指按下按钮 → `onVoiceStart()`（开始录音）
- 手指按住移动 → 监听垂直偏移（配合问题7）
- 手指抬起 → `onVoiceEnd()`（停止录音 + 发送）
- 点击 ⌨️ 图标 → 切换到文本模式

#### 文本模式
```
┌────────────────────────────────┐
│ [🎤]  [ 输入消息...      ] [➤] │
└────────────────────────────────┘
```

交互：
- 点击 🎤 图标 → 切换回语音模式
- TextField 正常输入
- 点击 ➤ 发送
- 长按 TextField 区域 → 切换回语音模式 + 开始录音（配合问题6）

#### 代码结构
```dart
class _VoiceComposerState extends State<_VoiceComposer> {
  bool _isVoiceMode = true; // 默认语音模式

  @override
  Widget build(BuildContext context) {
    return _isVoiceMode ? _buildVoiceMode() : _buildTextMode();
  }

  Widget _buildVoiceMode() { ... }  // 大号麦克风按钮 + 键盘切换
  Widget _buildTextMode() { ... }   // TextField + 麦克风切换
}
```

---

## 6. 文本输入时长按文本区切换语音输入

### 现状
文本模式下，操作 TextField 只聚焦编辑。

### 改动文件
`lib/screens/chat_screen.dart`（_VoiceComposer 内部）

### 实现方案
在文本模式的 TextField 外层包裹 `GestureDetector`：

```dart
Widget _buildTextMode() {
  return Row(
    return Row(
    children: [
      IconButton(
        icon: const Icon(Icons.mic),
        onPressed: () => setState(() => _isVoiceMode = true),
      ),
      Expanded(
        child: GestureDetector(
          onLongPressStart: (_) {
            // 切换到语音模式并开始录音
            setState(() => _isVoiceMode = true);
            widget.onVoiceStart();
          },
          onLongPressEnd: (_) {
            widget.onVoiceEnd();
          },
          child: TextField(
            // 原有的 TextField 配置...
          ),
        ),
      ),
      IconButton(
        icon: const Icon(Icons.send),
        onPressed: () => _handleSubmitted(widget.textController.text),
      ),
    ],
  );
}
```

---

## 7. 语音波形动画 + 上划取消

### 现状
录音时仅麦克风图标变红。

### 改动文件
`lib/screens/chat_screen.dart`（_VoiceComposer）、`lib/providers_recording_provider.dart`

### 7a. RecordingProvider 扩展

添加振幅获取和取消状态管理：

```dart
class RecordingProvider extends ChangeNotifier {
  // 新增
  double _currentAmplitude = 0.0;
  bool _isCancelling = false;
  Timer? _amplitudeTimer;

  double get currentAmplitude => _currentAmplitude;
  bool get isCancelling => _isCancelling;

  // 启动录音时同时启动振幅轮询
  Future<bool> startRecording() async {
    // ... 原有录音逻辑 ...
    _startAmplitudeMonitoring();
    return true;
  }

  void _startAmplitudeMonitoring() {
    _amplitudeTimer = Timer.periodic(const Duration(milliseconds: 100), (_) async {
      try {
        final amplitude = await _recorder.getAmplitude();
        _currentAmplitude = amplitude.current;
        notifyListeners();
      } catch (_) {}
    });
  }

  void setCancelling(bool value) {
    _isCancelling = value;
    notifyListeners();
  }

  void stopAmplitudeMonitoring() {
    _amplitudeTimer?.cancel();
    _amplitudeTimer = null;
    _currentAmplitude = 0.0;
    _isCancelling = false;
  }

  // 在 stopRecording / cancelRecording 中调用 stopAmplitudeMonitoring
}
```

### 7b. 语音模式按钮 UI（波形 + 取消手势）

```dart
Widget _buildVoiceMode() {
  final recordingProvider = context.watch<RecordingProvider>();
  final isRecording = recordingProvider.isRecording;
  final isCancelling = recordingProvider.isCancelling;

  return Container(
    padding: EdgeInsets.only(
      bottom: MediaQuery.of(context).padding.bottom,
    ).add(const EdgeInsets.all(8.0)),
    child: Row(
      children: [
        Expanded(
          child: GestureDetector(
            onLongPressStart: (_) {
              widget.onVoiceStart();
            },
            onLongPressMoveUpdate: (details) {
              if (!isRecording) return;
              final offset = details.localPosition.dy;
              final threshold = 80.0; // 向上滑动 80px 视为取消
              if (offset < -threshold) {
                recordingProvider.setCancelling(true);
                HapticFeedback.mediumImpact();
              } else {
                recordingProvider.setCancelling(false);
              }
            },
            onLongPressEnd: (_) {
              if (isCancelling) {
                context.read<RecordingProvider>().cancelRecording();
              } else {
                widget.onVoiceEnd();
              }
              recordingProvider.setCancelling(false);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: isCancelling
                    ? const LinearGradient: LinearGradient(colors: [
                      Colors.red.shade400,
                      Colors.red.shade700,
                    ])
                    : LinearGradient(
                        colors: [
                          Colors.green.shade300,
                          Colors.green.shade600,
                        ],
                      ),
              ),
              child: Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (isRecording)
                      _buildWaveform(recordingProvider.currentAmplitude),
                    const SizedBox(width: 8),
                    Icon(
                      isCancelling ? Icons.cancel : Icons.mic,
                      color: Colors.white,
                      size: 28,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      isCancelling ? '松手取消' : '按住说话',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          icon: const Icon(Icons.keyboard),
          onPressed: () => setState(() => _isVoiceMode = false),
          tooltip: '键盘输入',
        ),
      ],
    ),
  );
}

Widget _buildWaveform(double amplitude) {
  // 简单波形：根据振幅动态显示柱状条数量/高度
  final barCount = 5;
  final normalizedAmplitude = (amplitude / 1000).clamp(0.0, 1.0);

  return SizedBox(
    height: 24,
    width: 30,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: List.generate(barCount, (index) {
        final height = 4.0 + (normalizedAmplitude * 20.0);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          child: Container(
            width: 3,
            height: height,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      }),
    ),
  );
}
```

---

## 验证
- 默认底部显示"🎤 按住说话" + 键盘切换按钮
- 点击键盘图标 → 切换文本输入框
- 文本模式下长按输入 → 切回语音并录音
- 语音模式下长按麦克风按钮 → 绿色波形动画
- 录音中上滑 80px → 变红色 + "松手取消"
- 松手（取消区域） → 取消录音
- 松手（非取消区域） → 发送语音