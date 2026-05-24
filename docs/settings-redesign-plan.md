# 设置界面重构计划

## 当前状态分析

### 现状问题
- [settings_screen.dart](file:///d:/Repos/LLM/lib/screens/settings_screen.dart) 是一个单一长页面，所有配置卡片堆在一个 `ListView` 里滚动，没有分组、没有层级导航
- 配置卡片之间通过 `SizedBox(height: 16.0)` 分隔，非常粗糙
- 导航返回直接用 `context.go('/chat')`，不标准
- 缺少反馈、隐私政策、用户协议等常规设置项

### 现有文件结构
| 文件 | 职责 |
|------|------|
| `lib/screens/settings_screen.dart` | 设置主页面（StatefulWidget，管理所有表单控制器和状态） |
| `lib/screens/settings/deepseek_config_card.dart` | LLM API Key + 模型选择 |
| `lib/screens/settings/asr_config_card.dart` | ASR 语言选择 + 模型状态 |
| `lib/screens/settings/tts_config_card.dart` | TTS 开关 + 语速 |
| `lib/screens/settings/search_config_card.dart` | 搜索引擎选择 + API Key |
| `lib/screens/settings/embedding_config_card.dart` | Embedding 提供商 + API Key + 模型 |
| `lib/screens/settings/about_card.dart` | 当前仅显示 "关于 VoiceChat v0.1.0"，极度简陋 |
| `lib/screens/settings/status_badge.dart` | 通用状态标记组件 |
| `lib/domain/models/settings.dart` | `AppSettings` 扁平类（~25个字段）+ 枚举定义 |
| `lib/providers/settings_provider.dart` | 管理设置状态，通过 `FlutterSecureStorage` 持久化 |

---

## 方案设计

### 一、设置页面重构：分组 List → 详情子页/弹窗

#### 1.1 路由变更

```dart
// 新增路由（lib/app.dart）
GoRoute(
  path: '/settings/:section',    // 设置子页面
  pageBuilder: ...
),
GoRoute(
  path: '/settings/about/user-agreement',    // 用户协议
  pageBuilder: ...
),
GoRoute(
  path: '/settings/about/privacy-policy',    // 隐私政策
  pageBuilder: ...
),
```

#### 1.2 分组方案

设置主页面变为一个二级导航入口页，不再直接承载配置表单：

| 分组 | 图标 | 目标 | 说明 |
|------|------|------|------|
| **大模型配置** | `auto_awesome` | 子页面 `/settings/llm` | DeepSeek API Key、模型选择、深度思考开关 |
| **语音交互** | `record_voice_over` | 子页面 `/settings/voice` | ASR、TTS、VAD、打断延迟、音频检测、最大录音时长、声音提示 |
| **搜索与嵌入** | `search` | 子页面 `/settings/search` | 搜索引擎、Embedding 配置 |
| **记忆管理** | `psychology` | 子页面 `/settings/memory` | 收藏夹、衰减过期 |
| **意见反馈** | `feedback` | 弹窗（BottomSheet） | 填写反馈 → 发送 Email |
| **隐私与权限** | `shield` | 子页面 `/settings/privacy` | 麦克风权限、通知权限等 |
| **关于** | `info` | 子页面 `/settings/about` | 版本号、用户协议、隐私政策、开源许可 |

#### 1.3 新建文件

```
lib/screens/settings/
├── settings_screen.dart          # 重写：分组 List 入口页
├── settings_llm_screen.dart      # 大模型配置子页
├── settings_voice_screen.dart    # 语音交互子页
├── settings_search_screen.dart   # 搜索与嵌入子页
├── settings_memory_screen.dart   # 记忆管理子页
├── settings_privacy_screen.dart  # 隐私与权限子页
├── settings_about_screen.dart    # 关于子页
├── settings_feedback_sheet.dart  # 反馈 BottomSheet
├── settings_user_agreement.dart  # 用户协议页
├── settings_privacy_policy.dart  # 隐私政策页
├── deepseek_config_card.dart     # 保留（移入 llm 子页）
├── asr_config_card.dart          # 保留（移入 voice 子页）
├── tts_config_card.dart          # 保留（移入 voice 子页）
├── search_config_card.dart       # 保留（移入 search 子页）
├── embedding_config_card.dart    # 保留（移入 search 子页）
├── about_card.dart               # 保留重构
└── status_badge.dart             # 保留
```

#### 1.4 入口页 UI 设计

```dart
// SettingsScreen 使用 ListView + ListTile 分组
// 每组用 Card 包裹，内部为多个 ListTile
// 点击 ListTile → context.push('/settings/xxx') 或 showModalBottomSheet
```

按功能分组的 List，每组标题带 Section Header，每个 item 是 `ListTile` 带标题、副标题、图标和右侧箭头。

---

### 二、新增功能

#### 2.1 意见反馈 → Email 方案

- 用户填写反馈表单（主题、内容、可选联系方式）
- 使用 `url_launcher` 包打开系统邮件客户端（`mailto:` 协议）
- 邮件内容预填充表单数据
- 需要新增依赖：`url_launcher`

```dart
// 反馈表单字段
- 反馈类型：问题反馈 / 功能建议 / 其他
- 反馈内容（必填）
- 联系方式（可选，邮箱）
```

#### 2.2 关于 → 用户协议 & 隐私政策

- 两个独立的静态内容页面（`settings_user_agreement.dart` / `settings_privacy_policy.dart`）
- 内容为 Markdown/纯文本，使用 AppBar + SingleChildScrollView
- 可以内嵌在应用中，也可以通过 `url_launcher` 打开外部链接（如 GitHub Pages）

#### 2.3 隐私与权限

- 列出应用使用的权限：麦克风、存储、蓝牙
- 显示每个权限的授权状态
- 提供跳转系统设置的入口（使用 `permission_handler` 或 `app_settings` 包）
- 检查是否已有 `permission_handler` 依赖

---

### 三、AppSettings 模型：是否嵌套化？

#### 3.1 当前：扁平结构

```dart
class AppSettings {
  String deepseekApiKey;     // LLM
  String model;              // LLM
  bool deepThinkingEnabled;  // LLM
  bool contextInjectionEnabled; // LLM
  
  bool ttsEnabled;           // Voice
  double ttsSpeed;           // Voice
  AsrEngine asrEngine;       // Voice
  double vadMinSilenceDuration; // Voice
  // ... 等 25+ 字段平铺
}
```

#### 3.2 嵌套方案

```dart
class LlmSettings {
  String apiKey;
  String model;
  bool deepThinkingEnabled;
  bool contextInjectionEnabled;
}

class VoiceSettings {
  bool ttsEnabled;
  double ttsSpeed;
  AsrEngine asrEngine;
  String asrLanguageCode;
  bool asrMultiLangEnabled;
  double vadMinSilenceDuration;
  int interruptDelayMs;
  double audioDetectionThreshold;
  int maxRecordingDurationMs;
  bool soundAlertEnabled;
}

class SearchSettings {
  SearchEngine engine;
  String apiKey;
}

class EmbeddingSettings {
  String baseUrl;
  String apiKey;
  String model;
  String endpoint;
}

class AppSettings {
  LlmSettings llm;
  VoiceSettings voice;
  SearchSettings search;
  EmbeddingSettings embedding;
  InteractionMode interactionMode;
  int maxHistoryLength;
  // xunfei fields moved to VoiceSettings
}
```

#### 3.3 工作量评估

| 改动项 | 复杂度 | 说明 |
|--------|--------|------|
| `AppSettings` 及其 `copyWith`/`toMap`/`fromMap` | **高** | 需要递归处理嵌套 map |
| `SettingsProvider` 所有更新方法 | **中** | 每个 setter 需改为 `_settings.copyWith(voice: _settings.voice.copyWith(...))` |
| 所有消费 `AppSettings` 的地方 | **中** | 约 10+ 处引用需改为 `settings.voice.ttsSpeed` 形式 |
| 配置卡片组件 | **低** | 各卡片只引用自己的字段，改动小 |
| `ChatProvider` / `VoiceChatOrchestrator` | **中** | 需适配新的字段路径 |
| 数据库/序列化兼容 | **高** | `toMap`/`fromMap` 需保持向后兼容 |

**结论**：嵌套化在架构上更清晰，与 UI 的分组导航完美对应，但改动面较大。**建议保留现有扁平 AppSettings 结构**，理由：
1. 当前通过 `toMap` → JSON → `FlutterSecureStorage` 序列化，嵌套化需要改写序列化逻辑
2. 所有读取 `settings.xxx` 的地方（约 30+ 处）都需要改为 `settings.voice.xxx`
3. `copyWith` 嵌套调用链变长
4. 收益有限——仅是代码组织层面的改进，不影响用户可见功能

如果未来 AppSettings 继续膨胀（>40 字段），届时再做拆分更有价值。

---

## 实施步骤

### Step 1: 准备工作
- [ ] 添加 `url_launcher` 依赖到 `pubspec.yaml`
- [ ] 检查 `permission_handler` 是否已在项目中
- [ ] `flutter pub get`

### Step 2: 重构 SettingsScreen 为分组入口页
- [ ] 重写 `lib/screens/settings_screen.dart`：用 `ListView` 展示分组 `ListTile`
- [ ] 每个分组 item 点击后 `context.push('/settings/xxx')`
- [ ] 移除原有的所有配置卡片代码

### Step 3: 创建子页面
- [ ] `settings_llm_screen.dart`：整合 `DeepseekConfigCard` + 深度思考开关 + 上下文注入开关
- [ ] `settings_voice_screen.dart`：整合 `AsrConfigCard` + `TtsConfigCard` + VAD/打断/音频检测/录音时长滑块
- [ ] `settings_search_screen.dart`：整合 `SearchConfigCard` + `EmbeddingConfigCard`
- [ ] `settings_memory_screen.dart`：整合收藏夹入口 + 衰减过期按钮
- [ ] `settings_privacy_screen.dart`：权限列表 + 状态 + 跳转系统设置
- [ ] `settings_about_screen.dart`：版本号 + 用户协议入口 + 隐私政策入口

### Step 4: 新增反馈功能
- [ ] 创建 `settings_feedback_sheet.dart`（BottomSheet 表单）
- [ ] 表单字段：类型（下拉）、内容（必填）、联系方式（选填）
- [ ] 提交按钮 → 调用 `launchUrl(Uri.parse('mailto:...'))` 打开系统邮件

### Step 5: 新增用户协议 & 隐私政策页面
- [ ] `settings_user_agreement.dart`
- [ ] `settings_privacy_policy.dart`

### Step 6: 更新路由
- [ ] 在 `lib/app.dart` 添加 `/settings/llm`、`/settings/voice`、`/settings/search`、`/settings/memory`、`/settings/privacy`、`/settings/about`、`/settings/about/user-agreement`、`/settings/about/privacy-policy` 路由

### Step 7: 验证
- [ ] `dart format .`
- [ ] `flutter analyze`（无错误）
- [ ] `flutter test`（全部通过）
- [ ] 手动测试：各子页面导航、反馈邮件、权限跳转

---

## 风险与注意事项

1. **状态管理**：目前 `SettingsScreen` 持有所有 `TextEditingController` 和滑块状态，拆分后各子页面各自持有自己的 Controller，需确保子页面 dispose 时正确清理
2. **密码可见性**：API Key 的 `obscureApiKey` 状态需在各子页面独立管理
3. **自动保存**：`_scheduleAutoSave` 防抖逻辑需要拆分到各子页面，或提取为公共工具
4. **向后兼容**：路由变更后，所有 `context.go('/settings')` 的地方需确认行为不变
5. **Swip disabled**：`_swipeDisabledRoutes` 中需将 `/settings` 改为匹配所有 `/settings/*` 前缀