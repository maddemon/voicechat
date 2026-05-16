# Phase 0：Flutter 项目初始化 + 基础 UI

> 目标：跑通 Flutter 项目，搭好基础 UI 框架，能打字聊天。
> 预估时间：2-3 天
> **状态：✅ 基本完成**

---

## 0.1 安装 Flutter SDK

- [x] 下载 Flutter 3.24+ stable
- [x] 解压到 `C:\flutter`，添加环境变量
- [x] 运行 `flutter doctor` 确认环境

---

## 0.2 创建项目

```bash
flutter create --org com.yourcompany voicechat_app
cd voicechat_app
```

- [x] 项目创建成功
- [x] 首次运行 `flutter run` 能看到默认计数器 App

---

## 0.3 添加依赖

编辑 `pubspec.yaml`：

```yaml
dependencies:
  flutter:
    sdk: flutter

  # 状态管理
  provider: ^6.1.0

  # 网络请求
  dio: ^5.4.0

  # 工具
  uuid: ^4.4.0
  path_provider: ^2.1.0
  path: ^1.9.0
  shared_preferences: ^2.2.0
  go_router: ^14.0.0
  flutter_chat_core: ^2.0.0
  flutter_chat_ui: ^2.0.0
  file_picker: ^8.0.0

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^4.0.0
```

- [x] `flutter pub get` 成功，无依赖冲突

---

## 0.4 配置 Android

- [x] `minSdkVersion 26` (Android 8.0)
- [x] `targetSdkVersion 34`

---

## 0.5 创建目录结构

```
lib/
├── main.dart
├── app.dart
├── app_scaffold.dart
├── data/
│   ├── models/
│   └── repositories/
├── domain/
│   └── models/
├── database/
│   ├── tables.dart
│   ├── database.dart
│   └── daos/
├── providers/
├── services/
├── screens/
├── widgets/
└── utils/
android/
└── app/src/main/kotlin/com/yourcompany/voicechat_app/
    ├── MainActivity.kt
    ├── VoiceChatService.kt
    └── VoiceChatAccessibilityService.kt
```

- [x] 目录结构创建完成

---

## 0.6 实现导航框架（Drawer 式侧边栏）

- [x] 主界面为 ChatScreen，顶部 AppBar 左侧带汉堡菜单按钮
- [x] 左侧 Drawer 滑出，展示聊天记录 + Project 列表（分区域，数量受限）
- [x] Drawer 顶部显示用户信息区 + API Key 配置状态
- [x] Drawer 底部导航区：设置入口
- [x] 点击聊天记录/Project → 切换到对应对话
- [x] 点击底部设置 → 进入 SettingsScreen
- [x] 使用 Material Design 3

---

## 0.7 实现 ChatScreen 基础 UI

- [x] flutter_chat_ui 消息列表（左右气泡布局）
- [x] 底部文字输入框 + 发送按钮
- [x] 长按录音按钮
- [x] 流式输出（打字机效果）
- [x] 支持手动停止生成
- [x] 错误提示条

---

## 0.8 实现 ProjectListScreen

- [x] 空状态提示（"暂无 Project，点击创建"）
- [x] FAB 新建按钮
- [x] 项目卡片列表（名称、system prompt）
- [x] 右键菜单：设置 / 删除
- [x] PopScope 返回键导航到聊天页

---

## 0.9 实现 SettingsScreen

- [x] API Key 输入框（密码模式，可切换明文）
- [x] SharedPreferences 持久化存储
- [x] 模型选择（deepseek-chat / deepseek-reasoner）
- [x] TTS 开关
- [x] PopScope 返回键导航到聊天页

---

## 完成标志

✅ App 启动 → 主界面为聊天界面 → 无需创建 Project 即可聊天 → 点击汉堡菜单滑出 Drawer → 可查看聊天记录和 Projects → 点击设置进入设置页 → 点击 Projects 进入项目列表 → 创建 Project 后可上传文档和编辑提示词 → 系统返回键正确导航回聊天页

---

## 常见问题

| 问题                                   | 解决                                             |
| -------------------------------------- | ------------------------------------------------ |
| `flutter doctor` 报 Android SDK 未找到 | 安装 Android Studio，配置 ANDROID_HOME           |
| 依赖冲突                               | `flutter clean` + `flutter pub get`              |
| 模拟器无法启动                         | 使用真机调试，或安装 Android Emulator Hypervisor |