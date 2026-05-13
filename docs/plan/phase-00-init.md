# Phase 0：Flutter 项目初始化 + 基础 UI

> 目标：跑通 Flutter 项目，搭好基础 UI 框架，能打字聊天。
> 预估时间：2-3 天

---

## 0.1 安装 Flutter SDK

- [ ] 下载 Flutter 3.24+ stable
- [ ] 解压到 `C:\flutter`，添加环境变量
- [ ] 运行 `flutter doctor` 确认环境

---

## 0.2 创建项目

```bash
flutter create --org com.yourcompany voicechat_app
cd voicechat_app
```

- [ ] 项目创建成功
- [ ] 首次运行 `flutter run` 能看到默认计数器 App

---

## 0.3 添加依赖

编辑 `pubspec.yaml`：

```yaml
dependencies:
  flutter:
    sdk: flutter

  # 状态管理
  provider: ^6.1.0

  # 录音
  record: ^5.0.0

  # TTS
  flutter_tts: ^4.0.0

  # 数据库
  sqflite: ^2.3.0
  drift: ^2.18.0
  drift_flutter: ^0.1.0

  # 网络请求
  dio: ^5.4.0

  # 蓝牙
  flutter_blue_plus: ^1.32.0

  # 音频会话管理
  audio_session: ^0.1.21

  # 后台音频服务
  audio_service: ^0.18.15
  just_audio: ^0.9.42

  # 工具
  uuid: ^4.4.0
  path_provider: ^2.1.0
  path: ^1.9.0
  shared_preferences: ^2.2.0
  permission_handler: ^11.3.0

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^4.0.0
  drift_dev: ^2.18.0
  build_runner: ^2.4.0
```

- [ ] `flutter pub get` 成功，无依赖冲突

---

## 0.4 配置 Android

- [ ] `minSdkVersion 26` (Android 8.0)
- [ ] `targetSdkVersion 34`
- [ ] 申请必要权限（见 development-guide.md）

---

## 0.5 创建目录结构

```
lib/
├── main.dart
├── app.dart
├── models/
├── providers/
├── services/
├── database/
├── screens/
├── widgets/
└── utils/
android/
└── app/src/main/kotlin/com/yourcompany/voicechat_app/
    ├── MainActivity.kt
    ├── VoiceChatService.kt
    ├── VoiceChatMediaSession.kt
    └── VoiceChatAccessibilityService.kt
```

- [ ] 目录结构创建完成

---

## 0.6 实现导航框架（Drawer 式侧边栏）

参考 DeepSeek / 豆包 / Kimi 手机端交互：

- [ ] 主界面为 ChatScreen，顶部 AppBar 左侧带汉堡菜单按钮
- [ ] 左侧 Drawer 滑出，展示历史会话列表（按时间分组：今天 / 昨天 / 更早）
- [ ] Drawer 顶部显示用户信息区（头像、昵称）+ 设置入口图标
- [ ] Drawer 底部导航区：Projects 入口、设置入口
- [ ] 点击历史会话 → 切换到对应聊天
- [ ] 点击底部 Projects → 进入 ProjectListScreen
- [ ] 点击设置图标 → 进入 SettingsScreen
- [ ] Drawer 滑入/滑出动画流畅，使用 Material Design 3

---

## 0.7 实现 ChatScreen 基础 UI

- [ ] ListView 消息列表（左右气泡布局）
- [ ] 底部文字输入框 + 发送按钮
- [ ] 消息时间戳显示
- [ ] 支持滚动查看历史

---

## 0.8 实现 ProjectListScreen 骨架

- [ ] 空状态提示（"暂无 Project，点击创建"）
- [ ] FAB 新建按钮（占位）

---

## 0.9 实现 SettingsScreen 骨架

- [ ] API Key 输入框
- [ ] SharedPreferences 持久化存储
- [ ] 输入验证（非空检查）

---

## 完成标志

App 启动 → 主界面为聊天界面 → 点击汉堡菜单滑出 Drawer → 可查看历史会话列表 → 点击设置进入设置页 → 点击 Projects 进入项目列表 → 能打字发送消息并显示在聊天列表

---

## 常见问题

| 问题                                   | 解决                                             |
| -------------------------------------- | ------------------------------------------------ |
| `flutter doctor` 报 Android SDK 未找到 | 安装 Android Studio，配置 ANDROID_HOME           |
| 依赖冲突                               | `flutter clean` + `flutter pub get`              |
| 模拟器无法启动                         | 使用真机调试，或安装 Android Emulator Hypervisor |
