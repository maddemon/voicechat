# Phase 2：设置页全面扩展（大模型 + ASR + TTS）

**依赖**：无（独立于其他 Phase）
**涉及问题**：问题4（讯飞 ASR 配置）、问题9（设置页扩展）、问题10（TTS 语速）

---

## 涉及的模型改动

### AppSettings 模型扩展
文件：`lib/domain/models/settings.dart`

新增字段：
```dart
final String xunfeiAppId;
final String xunfeiApiKey;
final String xunfeiApiSecret;
```

更新 `copyWith()`、`toMap()`、`fromMap()` 方法。

```dart
AppSettings({
  ...
  this.xunfeiAppId = '',
  this.xunfeiApiKey = '',
  this.xunfeiApiSecret = '',
});

// toMap 增加
'xunfeiAppId': xunfeiAppId,
'xunfeiApiKey': xunfeiApiKey,
'xunfeiApiSecret': xunfeiApiSecret,

// fromMap 增加
xunfeiAppId: map['xunfeiAppId'] ?? '',
xunfeiApiKey: map['xunfeiApiKey'] ?? '',
xunfeiApiSecret: map['xunfeiApiSecret'] ?? '',
```

---

## 设置页 UI 重写

文件：`lib/screens/settings_screen.dart`

重新组织为 **4 个 Card 区域**，每个区域独立的 TextEditingController 管理。

### 区域 1：大模型配置（DeepSeek）
```
┌─ Card 1 ──────────────────────┐
│ 🔑 大模型配置 (DeepSeek)       │
│                                │
│ [API Key TextField     ]  👁️  │
│ [模型选择 Dropdown     ]       │
│                                │
│ [       保存       ]           │
└────────────────────────────────┘
```

- 现有的 DeepSeek API Key 配置保持不变
  - 带显示/隐藏切换
  - 带清除按钮
  - `initState` 时从 `SettingsProvider` 回显已保存值
- 模型选择 Dropdown（`deepseek-chat`, `deepseek-reasoner`）

### 区域 2：语音识别配置（讯飞 ASR）
```
┌─ Card 2 ──────────────────────┐
│ 🎙️ 语音识别配置 (讯飞)         │
│                                │
│ [App ID     TextField]        │
│ [API Key    TextField]  👁️  │
│ [API Secret TextField]  👁️  │
│                                │
│ [       保存       ]           │
└────────────────────────────────┘
```

- 三个 TextField，均支持隐藏/显示（API Key 和 Secret 默认隐藏）
- 保存时调用 `SettingsProvider.updateSettings()` 更新全部三项

### 区域 3：语音合成配置（TTS）
```
┌─ Card 3 ────────────────────────────────────┐
│ 🔊 语音合成配置 (TTS)                     │
│                                          │
│ [自动朗读 AI 回复] ●━━━━━━━━━○ 开启      │
│                                          │
│ 语速: 0.25 ───●─── 0.75                  │
│                                          │
└──────────────────────────────────────────┘
```

- TTS 开关 SwitchListTile（现有）
- TTS 语速 Slider（`0.25` ~ `0.75`，步长 `0.05`，显示当前值）

### 区域 4：关于
```
┌─ Card 4 ──────────────────────┐
│ ℹ️ 关于 VoiceChat              │
│          v0.1.0               │
└────────────────────────────────┘
```

---

## TTS 语速联动

### TtsService 扩展
文件：`lib/services/tts_service.dart`
```dart
Future<void> setSpeed(double speed) async {
  await _tts.setSpeechRate(speed);
}
```

### TtsProvider 调整
文件：`lib/providers/tts_provider.dart`

在 `speak()` 前，从 `SettingsProvider` 读取语速值：
```dart
Future<void> speak(String text) async {
  if (text.isEmpty) return;
  // 读取当前语速设置并应用到 TTS
  // （通过用户在构造函数中传入 SettingsProvider，或在 speak 时传入速度参数）
  await _tts.speak(text);
}
```

方案选择：在 `speak()` 方法增加可选参数 `double? speechRate`，调用处传入 `settingsProvider.settings.ttsSpeed`。

---

## 讯飞 ASR 凭证注入

### ChatRepository 扩展
文件：`lib/data/repositories/chat_repository.dart`
```dart
void updateAsrCredentials({
  required String appId,
  required String apiKey,
  required String apiSecret,
}) {
  // 重新创建 AsrService 实例
  // 或修改 AsrService 使其支持运行时更新凭证
}
```

方案一（推荐）：`AsrService` 增加 `updateCredentials()` 方法
```dart
void updateCredentials({
  required String appId,
  required String apiKey,
  required String apiSecret,
}) {
  _appId = appId;
  _apiKey = apiKey;
  _apiSecret = apiSecret;
}
```

### 发送语音时动态加载
文件：`/providers/chat_provider.dart`

在 `sendAudioMessage()` 开始时，从 `SettingsProvider` 读取 Xunfei 凭证并更新到 `ChatRepository`：
```dart
Future<void> sendAudioMessage({
  required Project? project,
  required String audioPath,
  required SettingsProvider settingsProvider,
}) async {
  // 先注入 ASR 凭证
  _repository.updateAsrCredentials(
    appId: settingsProvider.settings.xunfeiAppId,
    apiKey: settingsProvider.settings.xunfeiApiKey,
    apiSecret: settingsProvider.settings.xunfeiApiSecret,
  );
  // 然后继续原有逻辑
  ...
}
```

### 语音转写结果预览
在发送语音前，以 Dialog 或 SnackBar 展示 ASR 转写文本，让用户确认后可编辑再发送。

---

## 验证
- 设置页显示 4 个 Card 区域
- 所有输入框能正常输入、保存、回显
- TTS 语速滑块调整后 AI 回复朗读按新语速播放
- 配置正确的讯飞 ASR 凭证后，语音输入能转为文字