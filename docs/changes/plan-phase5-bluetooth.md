# Phase 56：蓝牙录音状态提示

**依赖**：无
**涉及问题**：问题8

---

## 8. 蓝牙耳机（蓝牙耳机操作无状态反馈

### 现状
`VoiceChatServiceProvider` 已监听蓝牙按钮事件（`EventChannel`），但无 UI 反馈。

### 改动文件
- `lib/providers/voice_chat_service_provider.dart`（增加录音状态管理）
- `lib/screens/chat_screen.dart`（添加状态指示横幅）

---

## VoiceChatServiceProvider 扩展

```dart
class VoiceChatServiceProvider extends ChangeNotifier {
  // 新增状态
  bool _isBluetoothRecording = false;
  bool get isBluetoothRecording => _isBluetoothRecording;

  // 当蓝牙按钮按下时
  void _onButtonDown() {
    _isButtonDown = true;
    _isBluetoothRecording = true;  // 标记蓝牙录音状态
    notifyListeners();
  }

  void _onButtonUp() {
    _isButtonDown = false;
    notifyListeners();
  }

  // 录音结束时清除蓝牙状态
  void clearBluetoothRecording() {
    _isBluetoothRecording = false;
    notifyListeners();
  }
}
```

---

## 聊天页面蓝牙状态指示

在 `chat_screen.dart` 的 `build` 方法中，AppBar 下方或 body 顶部添加状态横幅：

```dart
// 在 Column 的第一个 children
Consumer<VoiceChatServiceProvider>(
  builder: (context, service, _) {
    if (service.isBluetoothRecording) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        color: Colors.green.shade100,
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Colors.green,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '蓝牙录音中...',
              style: TextStyle(
                color: Colors.green.shade800,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }
    if (service.isButtonDown) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        color: Colors.blue.shade100,
        child: Row(
          children: [
            const SizedBox(
              width: 8,
              height: 8,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Text(
              '蓝牙已连接...',
              style: TextStyle(
                color: Colors.blue.shade800,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  },
),
```

---

## 蓝牙触摸手势兼容

对于无实体键的无线蓝牙耳机（触摸式操作），实现以下流程：

1. 用户触摸蓝牙耳机 → 系统识别为 media button down → `EventChannel` 接收 `onButtonDown`
2. 应用显示"蓝牙录音中..."提示
3. 同时自动调用 `RecordingProvider.startRecording()`
4. 用户再次触摸（松手）→ `onButtonUp` → 调用 `RecordingProvider.stopRecording()`
5. 停止后清除蓝牙录音状态

```dart
// 在 VoiceChatServiceProvider 中联动 RecordingProvider
void _onButtonDown() {
  _isButtonDown = true;
  _isBluetoothRecording = true;
  notifyListeners();
  // 需要外部传入 RecordingProvider 或通过回调
  _onBluetoothRecordingStart?.call();
}

void _onButtonUp() {
  _isButtonDown = false;
  notifyListeners();
  _onBluetoothRecordingEnd?.call();
}
```

在 `main.dart` 或聊天页面初始化时注册回调：
```dart
// ChatScreen initState
WidgetsBinding.instance.addPostFrameCallback((_) {
  final voiceService = context.read<VoiceChatServiceProvider>();
  voiceService.onBluetoothRecordingStart = () {
    context.read<RecordingProvider>().startRecording;
  voiceService.onBluetoothRecordingEnd = () async {
    // 类似 _handleVoiceSend 的逻辑
    final path = await context.read<RecordingProvider>().stopRecording();
    if (path != null) {
      // 发送语音
    }
    voiceService.clearBluetoothRecording();
  };
});
```

---

## 验证
- 蓝牙耳机触摸触发录音 → app 显示"蓝牙录音中..."横幅
- 松手 → 语音发送
- 正常 app 内录音 → 不影响蓝牙状态指示