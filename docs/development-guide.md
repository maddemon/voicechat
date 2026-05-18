# 开发指南 — VoiceChat App

## 1. 开发环境搭建

### 1.1 安装 Flutter SDK

```bash
# 下载 Flutter 3.24+ stable
# https://docs.flutter.dev/get-started/install/windows

# 解压到 C:\flutter，添加环境变量
setx PATH "%PATH%;C:\flutter\bin"

# 验证安装
flutter doctor
```

### 1.2 安装 Android Studio

- 下载 Android Studio
- 安装 Android SDK (API 26-34)
- 安装 Android SDK Command-line Tools
- 配置 ANDROID_HOME 环境变量

### 1.3 VSCode 配置

安装插件：

- Flutter
- Dart
- Kotlin
- Android iOS Emulator

---

## 2. 项目创建与配置

### 2.1 创建项目

```bash
flutter create --org com.zlj voicechat_app
cd voicechat_app
```

### 2.2 修改 pubspec.yaml

```yaml
name: voicechat_app
description: "An AI voice chat app for Bluetooth headphones."
publish_to: 'none'
version: 0.1.0+1

environment:
  sdk: ^3.0.0

dependencies:
  flutter:
    sdk: flutter

  provider: ^6.1.0
  go_router: ^14.0.0
  uuid: ^4.4.0
  path_provider: ^2.1.0
  path: ^1.9.0
  shared_preferences: ^2.2.0
  dio: ^5.4.0
  intl: ^0.19.0
  file_picker: ^8.0.0
  flutter_chat_core: ^2.0.0
  flutter_chat_ui: ^2.0.0
  drift: ^2.11.0
  sqlite3_flutter_libs: ^0.5.0
  crypto: ^3.0.0
  flutter_tts: ^4.0.0
  record: ^6.2.0

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^4.0.0
  drift_dev: ^2.11.0
  build_runner: ^2.4.0
  sqlite3: ^2.0.0

flutter:
  uses-material-design: true
```

### 2.3 配置 Android

#### android/app/build.gradle

```gradle
plugins {
    id "com.android.application"
    id "kotlin-android"
    id "dev.flutter.flutter-gradle-plugin"
}

android {
    namespace = "com.zlj.voicechat_app"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_1_8
        targetCompatibility = JavaVersion.VERSION_1_8
    }

    kotlinOptions {
        jvmTarget = "1.8"
    }

    defaultConfig {
        applicationId = "com.zlj.voicechat_app"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "0.1.0"
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.debug
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
}

> **注意**：如果编译报 `Unresolved reference 'MediaSessionCompat'`，说明 `androidx.media:media` 版本已移除该类。请删除该依赖，并确保 [VoiceChatMediaSession.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatMediaSession.kt) 使用平台 `android.media.session.MediaSession` API。

#### android/app/src/main/AndroidManifest.xml

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <!-- 网络权限 -->
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />

    <!-- 录音权限 -->
    <uses-permission android:name="android.permission.RECORD_AUDIO" />

    <!-- 前台 Service 权限 -->
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MICROPHONE" />

    <!-- 唤醒锁权限 -->
    <uses-permission android:name="android.permission.WAKE_LOCK" />

    <!-- 蓝牙权限 -->
    <uses-permission android:name="android.permission.BLUETOOTH" />
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" />
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />

    <!-- 无障碍服务权限 -->
    <uses-permission android:name="android.permission.BIND_ACCESSIBILITY_SERVICE" />

    <!-- 通知权限 -->
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />

    <application
        android:label="VoiceChat"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher">

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            android:theme="@style/LaunchTheme"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
            android:hardwareAccelerated="true"
            android:windowSoftInputMode="adjustResize">
            <meta-data
                android:name="io.flutter.embedding.android.NormalTheme"
                android:resource="@style/NormalTheme" />
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <!-- 前台 Service -->
        <service
            android:name=".VoiceChatService"
            android:foregroundServiceType="microphone"
            android:exported="false" />

        <!-- 无障碍服务 -->
        <service
            android:name=".VoiceChatAccessibilityService"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE"
            android:exported="true">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data
                android:name="android.accessibilityservice"
                android:resource="@xml/accessibility_service_config" />
        </service>

        <meta-data
            android:name="flutterEmbedding"
            android:value="2" />
    </application>
</manifest>
```

#### android/app/src/main/res/xml/accessibility_service_config.xml

```xml
<?xml version="1.0" encoding="utf-8"?>
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:description="@string/accessibility_service_description"
    android:packageNames="com.zlj.voicechat_app"
    android:accessibilityEventTypes="typeAllMask"
    android:accessibilityFlags="flagDefault|flagRequestFilterKeyEvents"
    android:canRequestFilterKeyEvents="true"
    android:canRetrieveWindowContent="true"
    android:settingsActivity="com.zlj.voicechat_app.MainActivity" />
```

#### android/app/src/main/res/values/strings.xml

```xml
<resources>
    <string name="accessibility_service_description">VoiceChat 无障碍服务用于响应蓝牙耳机按键，无需此权限也可使用基础功能。</string>
</resources>
```

---

## 3. 运行项目

```bash
# 获取依赖
flutter pub get

# 运行（连接真机或模拟器）
flutter run

# 热重载：按 r
# 热重启：按 R
# 退出：按 q
```

### 3.1 无线调试（红米 K40/小米手机）

通过 Android Studio 的 "Pair using Wi-Fi" 功能无线连接：

1. 手机开启 **开发者选项 → 无线调试 → 使用配对码配对设备**
2. Android Studio 设备选择下拉框 → **"Pair using Wi-Fi"** → 输入配对码
3. 配对成功后选择设备运行

如果直接在终端连接：

```bash
# 首次需要配对（端口号以手机屏幕显示为准）
adb pair 192.168.x.x:端口号
# 输入配对码

# 连接（端口通常为 5555 或配对时的端口）
adb connect 192.168.x.x:5555

# 确认已连接
adb devices
```

> **注意**：`adb` 需要添加到系统 PATH。如果报 `adb: command not found`，用完整路径：
> ```bash
> D:\Android\Sdk\platform-tools\adb.exe connect ...
> ```

### 3.2 小米手机安装失败处理

如果 `flutter run` 报 `INSTALL_FAILED_USER_RESTRICTED: Install canceled by user`：

1. 打开 **开发者选项 → USB 调试（安全设置）**（注意不是 "USB 安装"）
2. 确保手机 **亮屏且已解锁**
3. 如果还不行，先卸载旧版本：`adb uninstall com.zlj.voicechat_app`
4. 再运行 `flutter run`

---

## 4. 关键开发规范

### 4.1 目录结构

```
lib/
├── main.dart                    # 入口
├── app.dart                     # MaterialApp 配置
├── data/                        # 数据层
│   ├── models/                  # API 原始模型（映射外部 API 响应）
│   │   ├── deepseek_response.dart
│   │   └── xunfei_asr_response.dart
│   └── repositories/            # 仓库层：聚合 Services，转换数据
│       ├── chat_repository.dart
│       └── project_repository.dart
├── domain/                      # 领域层（可选，简单项目可合并到 data）
│   └── models/                  # 干净领域模型
│       ├── project.dart
│       ├── message.dart
│       └── settings.dart
├── database/                    # 数据库层（drift）
│   ├── database.dart            # 数据库初始化
│   ├── tables.dart              # 表定义
│   └── daos/                    # DAO 封装
│       ├── project_dao.dart
│       └── message_dao.dart
├── providers/                   # 状态管理（ViewModel）
│   ├── project_provider.dart
│   ├── chat_provider.dart
│   ├── recording_provider.dart
│   └── settings_provider.dart
├── services/                    # 外部 API 封装（Service 层）
│   ├── asr_service.dart
│   ├── llm_service.dart
│   ├── tts_service.dart
│   ├── vad_service.dart
│   └── audio_service.dart
├── screens/                     # 页面（View 层）
│   ├── main_screen.dart
│   ├── chat_screen.dart
│   ├── project_list_screen.dart
│   ├── project_form_screen.dart
│   └── settings_screen.dart
├── widgets/                     # 复用组件
│   ├── chat_bubble.dart
│   ├── project_card.dart
│   ├── recording_indicator.dart
│   └── project_selector.dart
└── utils/                       # 工具
    ├── constants.dart
    ├── extensions.dart
    └── helpers.dart
```

### 4.2 命名规范

- 文件：snake_case.dart
- 类：PascalCase
- 方法/变量：camelCase
- 常量：kPascalCase

### 4.3 异步处理

```dart
// 使用 async/await，避免嵌套
Future<void> sendMessage(String text) async {
  try {
    setLoading(true);
    final response = await _llmService.chatStream(text);
    await _database.insertMessage(response);
    setLoading(false);
  } catch (e) {
    setLoading(false);
    showError('发送失败: $e');
  }
}
```

### 4.4 错误处理

```dart
// 统一错误处理
try {
  final result = await someAsyncOperation();
} on DioException catch (e) {
  // 网络错误
  if (e.type == DioExceptionType.connectionTimeout) {
    showError('连接超时，请检查网络');
  }
} on FormatException catch (e) {
  // 数据解析错误
  showError('数据格式错误');
} catch (e) {
  // 未知错误
  showError('发生未知错误: $e');
}
```

---

## 5. 调试技巧

### 5.1 原生模块调试

```bash
# 查看 Android 日志
flutter logs

# 过滤特定 TAG
adb logcat -s VoiceChatService:D VoiceChatMediaSession:D

# 查看所有 Flutter 日志
adb logcat | grep flutter
```

> **提示**：如果 `adb` 报 `command not found`，使用完整路径 `D:\Android\Sdk\platform-tools\adb.exe` 或将 `platform-tools` 目录添加到系统 PATH。

### 5.2 蓝牙按键调试

```bash
# 监听所有按键事件
adb shell getevent -l

# 查看 MediaSession 状态
adb shell dumpsys media_session
```

### 5.3 性能调试

```bash
# 性能 overlay
flutter run --profile

# 查看 GPU 渲染
# 开发者选项 -> GPU 渲染分析
```

### 5.4 常见错误

| 错误                                                              | 原因                                 | 解决                                                                       |
| ----------------------------------------------------------------- | ------------------------------------ | -------------------------------------------------------------------------- |
| `MissingPluginException`                                          | 插件未注册                           | `flutter clean` + `flutter pub get`                                        |
| `PlatformException`                                               | 原生代码异常                         | 检查 Android 日志                                                          |
| `MissingForegroundServiceTypeException`                           | Android 14 需要声明前台服务类型      | 在 AndroidManifest.xml 添加 `foregroundServiceType`                        |
| `SecurityException`                                               | 权限未申请                           | 检查权限是否已申请                                                         |
| `Bad state: Could not determine run package name`                 | Flutter 构建缓存损坏                 | `flutter clean` + 删除 `android/.dart_tool` + `flutter pub get`            |
| `RecordLinux` 缺少 `startStream` / `hasPermission` 参数不匹配     | `record_linux` 版本与 `record_platform_interface` 不兼容 | `flutter pub upgrade --major-versions record`                               |
| `Unresolved reference 'MediaSessionCompat'`                       | `androidx.media:media` 版本已移除 `MediaSessionCompat` 类 | 删除该依赖，改用平台 `android.media.session.MediaSession` API              |
| `INSTALL_FAILED_USER_RESTRICTED: Install canceled by user`        | 小米手机安全限制                     | 开启 USB 调试（安全设置）+ 亮屏解锁，或 `adb uninstall` 后重试             |
| `adb: command not found`                                          | ADB 未在 PATH 中                     | 将 `D:\Android\Sdk\platform-tools` 添加到系统 PATH，或用完整路径调用       |
| `adb.exe: failed to install ... Failure [INSTALL_FAILED_USER_RESTRICTED]` | 小米/红米无线安装限制           | 亮屏解锁后重试；打开开发者选项 → USB 调试（安全设置）                      |

---

## 6. 构建发布

### 6.1 构建 APK

```bash
# 调试版
flutter build apk

# 发布版
flutter build apk --release

# 输出路径：build/app/outputs/flutter-apk/app-release.apk
```

### 6.2 构建 AAB（Google Play）

```bash
flutter build appbundle
```

### 6.3 签名配置

#### android/app/build.gradle

```gradle
android {
    // ...

    signingConfigs {
        release {
            keyAlias 'voicechat'
            keyPassword 'your-key-password'
            storeFile file('voicechat.keystore')
            storePassword 'your-store-password'
        }
    }

    buildTypes {
        release {
            signingConfig signingConfigs.release
            // ...
        }
    }
}
```

---

## 7. 真机测试清单

### 7.1 红米 K40 (MIUI/HyperOS) 测试要点

- [ ] 开启 USB 调试（安全设置）：开发者选项 → USB 调试（安全设置）→ 开启
- [ ] 关闭"耳机唤醒小爱"：设置 -> 小爱同学 -> 耳机唤醒 -> 关闭
- [ ] 添加省电白名单：设置 -> 应用设置 -> 应用管理 -> VoiceChat -> 省电策略 -> 无限制
- [ ] 开启自启动：设置 -> 应用设置 -> 权限 -> 自启动 -> VoiceChat
- [ ] 锁定多任务：最近任务 -> 长按 VoiceChat -> 锁定
- [ ] 测试无线 ADB 连接：`adb connect <IP>:5555`（或通过 Android Studio Pair using Wi-Fi）
- [ ] 测试息屏录音：锁屏 -> 按耳机键 -> 说话 -> 解锁查看

### 7.2 通用测试流程

```
1. 安装 APK（无线：adb install 或 Android Studio 直接运行）
2. 首次启动：权限申请（录音、通知、蓝牙）
3. 设置页：输入 DeepSeek API Key
4. 创建 Project：名称 + System Prompt
5. 进入对话：
   a. 文字输入测试
   b. 蓝牙按键录音测试（前台）
   c. 蓝牙按键录音测试（后台）
   d. 蓝牙按键录音测试（息屏）
6. 切换 Project：验证上下文隔离
7. 长时间测试：连续对话 30 分钟
8. 异常测试：断网、低电量、来电打断
```

---

## 8. 测试

### 8.1 Widget 测试

验证 UI 组件渲染和用户交互（点击、输入、滚动）：

```bash
# 运行单个测试
flutter test test/widgets/chat_bubble_test.dart

# 运行所有测试
flutter test
```

参考 skill：`flutter-add-widget-test`

### 8.2 集成测试

端到端测试，验证完整用户流程（蓝牙触发 → 录音 → ASR → LLM → TTS）：

```bash
# 运行集成测试
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/app_test.dart
```

参考 skill：`flutter-add-integration-test`

---

## 9. Widget 预览

开发时可以用 `@Preview` 注解独立渲染单个组件，无需启动完整 App：

```dart
import 'package:flutter/widget_previews.dart';

@Preview(name: '聊天气泡', group: 'Chat')
Widget chatBubblePreview() => const ChatBubble(
  role: MessageRole.assistant,
  content: '你好，我是 AI 助手',
);
```

在 VS Code 中打开 "Flutter Widget Preview" 面板即可实时查看。

参考 skill：`flutter-add-widget-preview`

---

## 10. 项目 Rules

项目根目录的 `.trae/rules/project_rules.md` 定义了 AI 必须遵守的规则，包括：

- 技术栈锁定（dio、drift、go_router 等强制选型）
- 目录结构规范
- MVVM 分层约束
- 命名规范
- 项目行为规则（完成 Phase 后更新文档等）

AI 每次对话会自动加载这些规则，无需手动调用。

## 11. 可用 Skills

以下 skills 已安装，AI 在遇到对应任务时会自动参考详细步骤：

| Skill                             | 用途               |
| --------------------------------- | ------------------ |
| flutter-setup-declarative-routing | go_router 路由配置 |
| flutter-add-widget-test           | Widget 测试编写    |
| flutter-add-integration-test      | 集成测试编写       |
| flutter-add-widget-preview        | Widget 预览        |
| flutter-fix-layout-issues         | 布局错误排查       |

---

## 12. 提交规范

```bash
# 提交信息格式
type(scope): subject

# type 类型
feat:     新功能
fix:      修复
docs:     文档
style:    格式（不影响代码运行的变动）
refactor: 重构
perf:     性能优化
test:     测试
chore:    构建过程或辅助工具的变动

# 示例
git commit -m "feat(audio): 实现蓝牙按键触发录音"
git commit -m "fix(service): 修复息屏后 Service 被杀"
git commit -m "docs(readme): 更新安装说明"
```
