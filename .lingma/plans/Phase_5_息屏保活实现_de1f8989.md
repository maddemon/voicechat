# Phase 5：息屏保活 + 白名单引导实施计划

## 目标
确保 VoiceChat App 在息屏状态下能够持续运行，蓝牙按键仍能正常触发录音功能，并引导用户完成必要的系统设置。

## 技术方案
采用**纯原生 Kotlin 方案**，所有检测、判断和引导逻辑均在 Android 原生层实现，通过 MethodChannel 暴露给 Flutter 层调用。

---

## 第一阶段：核心基础设施（1-2天）

### 1.1 添加必要权限到 AndroidManifest.xml

**文件**: `android/app/src/main/AndroidManifest.xml`

需要添加的权限：
```xml
<!-- 电池优化豁免权限 -->
<uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" />
<!-- 开机自启动广播接收权限 -->
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />
<!-- 后台服务类型声明（Android 14+） -->
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_SPECIAL_USE" />
```

同时需要在 `<application>` 标签内注册 BootReceiver：
```xml
<receiver
    android:name=".BootReceiver"
    android:enabled="true"
    android:exported="true">
    <intent-filter>
        <action android:name="android.intent.action.BOOT_COMPLETED" />
        <action android:name="android.intent.action.QUICKBOOT_POWERON" />
    </intent-filter>
</receiver>
```

### 1.2 创建 BatteryOptimizationHelper.kt

**文件**: `android/app/src/main/kotlin/com/zlj/voicechat_app/BatteryOptimizationHelper.kt`

核心功能：
- 检测应用是否在电池优化白名单中（使用 `PowerManager.isIgnoringBatteryOptimizations()`）
- 请求电池优化豁免（发送 `ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` Intent）
- 针对不同 ROM 提供特定的设置页面跳转

关键代码结构：
```kotlin
class BatteryOptimizationHelper(private val context: Context) {
    
    // 检测是否在白名单
    fun isIgnoringBatteryOptimizations(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val powerManager = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        return powerManager.isIgnoringBatteryOptimizations(context.packageName)
    }
    
    // 请求豁免
    fun requestIgnoreBatteryOptimizations(activity: Activity) {
        val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
            data = Uri.parse("package:${context.packageName}")
        }
        activity.startActivity(intent)
    }
    
    // 跳转到特定厂商的设置页
    fun openBatterySettings(activity: Activity) {
        when (getRomType()) {
            RomType.MIUI -> openMiuiBatterySettings(activity)
            RomType.COLOROS -> openColorOsBatterySettings(activity)
            RomType.ORIGINOS -> openOriginOsBatterySettings(activity)
            else -> openGenericBatterySettings(activity)
        }
    }
}
```

### 1.3 创建 AutoStartHelper.kt

**文件**: `android/app/src/main/kotlin/com/zlj/voicechat_app/AutoStartHelper.kt`

核心功能：
- 检测自启动权限状态（通过检查 BOOT_COMPLETED 广播接收器是否启用）
- 跳转到各厂商的自启动管理页面

关键实现：
```kotlin
class AutoStartHelper(private val context: Context) {
    
    // 检测自启动是否可用（间接检测）
    fun isAutoStartEnabled(): Boolean {
        val pm = context.packageManager
        val receiver = ComponentName(context, BootReceiver::class.java)
        val state = pm.getComponentEnabledSetting(receiver)
        return state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED
    }
    
    // 跳转到自启动设置页
    fun openAutoStartSettings(activity: Activity) {
        when (getRomType()) {
            RomType.MIUI -> openMiuiAutoStart(activity)
            RomType.COLOROS -> openColorOsAutoStart(activity)
            RomType.ORIGINOS -> openOriginOsAutoStart(activity)
            else -> openAppDetailsSettings(activity)
        }
    }
}
```

### 1.4 创建 BootReceiver.kt

**文件**: `android/app/src/main/kotlin/com/zlj/voicechat_app/BootReceiver.kt`

功能：接收开机完成广播，自动启动前台 Service

```kotlin
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || 
            intent.action == "android.intent.action.QUICKBOOT_POWERON") {
            // 启动前台 Service
            val serviceIntent = Intent(context, VoiceChatService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(serviceIntent)
            } else {
                context.startService(serviceIntent)
            }
        }
    }
}
```

### 1.5 创建 TaskLockHelper.kt

**文件**: `android/app/src/main/kotlin/com/zlj/voicechat_app/TaskLockHelper.kt`

功能：检测是否支持多任务锁定检测，并提供图文教程指引

```kotlin
class TaskLockHelper(private val context: Context) {
    
    // 检测是否已锁定（部分 ROM 支持）
    fun isTaskLocked(): Boolean {
        // 大多数 ROM 不支持直接检测，返回 false 表示需要引导
        return false
    }
    
    // 显示锁定教程对话框
    fun showTaskLockGuide(activity: Activity) {
        // 根据 ROM 类型显示不同的图文教程
        val romType = getRomType()
        showCustomDialog(activity, romType)
    }
}
```

### 1.6 创建 XiaomiConflictDetector.kt

**文件**: `android/app/src/main/kotlin/com/zlj/voicechat_app/XiaomiConflictDetector.kt`

功能：检测小爱同学是否启用了耳机唤醒，并提供关闭引导

```kotlin
class XiaomiConflictDetector(private val context: Context) {
    
    // 检测是否为 MIUI 系统
    fun isMiuiDevice(): Boolean {
        return !TextUtils.isEmpty(getSystemProperty("ro.miui.ui.version.name"))
    }
    
    // 检测小爱耳机唤醒是否开启（通过反射或读取系统属性）
    fun isXiaoAiHeadsetWakeEnabled(): Boolean {
        // 尝试读取系统属性或通过反射检测
        // 如果无法检测，返回 true 表示可能存在冲突
        return true
    }
    
    // 跳转到小爱设置页
    fun openXiaoAiSettings(activity: Activity) {
        val intent = Intent().apply {
            component = ComponentName(
                "com.miui.voiceassist",
                "com.miui.voiceassist.settings.HeadsetSettingsActivity"
            )
        }
        try {
            activity.startActivity(intent)
        } catch (e: Exception) {
            // 降级：打开小爱主设置页
            openGenericXiaoAiSettings(activity)
        }
    }
}
```

### 1.7 创建 RomUtils.kt

**文件**: `android/app/src/main/kotlin/com/zlj/voicechat_app/RomUtils.kt`

功能：识别当前设备的 ROM 类型

```kotlin
object RomUtils {
    enum class RomType {
        MIUI, COLOROS, ORIGINOS, HARMONY, SAMSUNG, GENERIC
    }
    
    fun getRomType(): RomType {
        val brand = Build.BRAND.lowercase()
        val manufacturer = Build.MANUFACTURER.lowercase()
        
        return when {
            brand.contains("xiaomi") || brand.contains("redmi") || 
            manufacturer.contains("xiaomi") -> RomType.MIUI
            brand.contains("oppo") || brand.contains("oneplus") || 
            manufacturer.contains("oppo") -> RomType.COLOROS
            brand.contains("vivo") || manufacturer.contains("vivo") -> RomType.ORIGINOS
            brand.contains("huawei") || brand.contains("honor") -> RomType.HARMONY
            brand.contains("samsung") -> RomType.SAMSUNG
            else -> RomType.GENERIC
        }
    }
    
    private fun getSystemProperty(key: String): String {
        return try {
            val cls = Class.forName("android.os.SystemProperties")
            val method = cls.getMethod("get", String::class.java)
            method.invoke(null, key) as String
        } catch (e: Exception) {
            ""
        }
    }
}
```

---

## 第二阶段：Flutter 层集成（0.5-1天）

### 2.1 扩展 MainActivity.kt 的 MethodChannel

**文件**: `android/app/src/main/kotlin/com/zlj/voicechat_app/MainActivity.kt`

在现有的 MethodChannel handler 中添加新的方法：

```kotlin
MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SERVICE_CHANNEL).setMethodCallHandler { call, result ->
    when (call.method) {
        "startService" -> { /* 已有实现 */ }
        "stopService" -> { /* 已有实现 */ }
        
        // 新增方法
        "checkBatteryOptimization" -> {
            val helper = BatteryOptimizationHelper(this)
            result.success(helper.isIgnoringBatteryOptimizations())
        }
        "requestBatteryOptimization" -> {
            val helper = BatteryOptimizationHelper(this)
            helper.requestIgnoreBatteryOptimizations(this)
            result.success(true)
        }
        "openBatterySettings" -> {
            val helper = BatteryOptimizationHelper(this)
            helper.openBatterySettings(this)
            result.success(true)
        }
        
        "checkAutoStart" -> {
            val helper = AutoStartHelper(this)
            result.success(helper.isAutoStartEnabled())
        }
        "openAutoStartSettings" -> {
            val helper = AutoStartHelper(this)
            helper.openAutoStartSettings(this)
            result.success(true)
        }
        
        "checkTaskLock" -> {
            val helper = TaskLockHelper(this)
            result.success(helper.isTaskLocked())
        }
        "showTaskLockGuide" -> {
            val helper = TaskLockHelper(this)
            helper.showTaskLockGuide(this)
            result.success(true)
        }
        
        "checkXiaoAiConflict" -> {
            val detector = XiaomiConflictDetector(this)
            val hasConflict = detector.isMiuiDevice() && detector.isXiaoAiHeadsetWakeEnabled()
            result.success(hasConflict)
        }
        "openXiaoAiSettings" -> {
            val detector = XiaomiConflictDetector(this)
            detector.openXiaoAiSettings(this)
            result.success(true)
        }
        
        else -> result.notImplemented()
    }
}
```

### 2.2 创建 BackgroundKeepAliveService.dart

**文件**: `lib/services/background_keep_alive_service.dart`

封装所有原生方法的 Dart 调用：

```dart
import 'package:flutter/services.dart';

class BackgroundKeepAliveService {
  static const _channel = MethodChannel('com.zlj.voicechat/service');
  
  // 电池优化相关
  Future<bool> checkBatteryOptimization() async {
    try {
      final result = await _channel.invokeMethod('checkBatteryOptimization');
      return result as bool;
    } catch (e) {
      debugPrint('检查电池优化状态失败: $e');
      return false;
    }
  }
  
  Future<void> requestBatteryOptimization() async {
    try {
      await _channel.invokeMethod('requestBatteryOptimization');
    } catch (e) {
      debugPrint('请求电池优化豁免失败: $e');
    }
  }
  
  Future<void> openBatterySettings() async {
    try {
      await _channel.invokeMethod('openBatterySettings');
    } catch (e) {
      debugPrint('打开电池设置失败: $e');
    }
  }
  
  // 自启动相关
  Future<bool> checkAutoStart() async {
    try {
      final result = await _channel.invokeMethod('checkAutoStart');
      return result as bool;
    } catch (e) {
      debugPrint('检查自启动状态失败: $e');
      return false;
    }
  }
  
  Future<void> openAutoStartSettings() async {
    try {
      await _channel.invokeMethod('openAutoStartSettings');
    } catch (e) {
      debugPrint('打开自启动设置失败: $e');
    }
  }
  
  // 多任务锁定相关
  Future<bool> checkTaskLock() async {
    try {
      final result = await _channel.invokeMethod('checkTaskLock');
      return result as bool;
    } catch (e) {
      debugPrint('检查任务锁定状态失败: $e');
      return false;
    }
  }
  
  Future<void> showTaskLockGuide() async {
    try {
      await _channel.invokeMethod('showTaskLockGuide');
    } catch (e) {
      debugPrint('显示任务锁定引导失败: $e');
    }
  }
  
  // 小爱冲突相关
  Future<bool> checkXiaoAiConflict() async {
    try {
      final result = await _channel.invokeMethod('checkXiaoAiConflict');
      return result as bool;
    } catch (e) {
      debugPrint('检查小爱冲突失败: $e');
      return false;
    }
  }
  
  Future<void> openXiaoAiSettings() async {
    try {
      await _channel.invokeMethod('openXiaoAiSettings');
    } catch (e) {
      debugPrint('打开小爱设置失败: $e');
    }
  }
}
```

---

## 第三阶段：UI 引导界面（1-1.5天）

### 3.1 创建 BackgroundSettingsScreen.dart

**文件**: `lib/screens/background_settings_screen.dart`

完整的后台保活设置引导页面，包含：
- 电池优化白名单检测与引导卡片
- 自启动权限检测与引导卡片
- 多任务锁定引导卡片
- 小爱冲突检测与引导卡片（仅 MIUI 设备显示）
- 一键检测所有设置按钮
- 进度指示器（显示已完成多少项设置）

页面结构：
```dart
class BackgroundSettingsScreen extends StatefulWidget {
  const BackgroundSettingsScreen({super.key});
  
  @override
  State<BackgroundSettingsScreen> createState() => _BackgroundSettingsScreenState();
}

class _BackgroundSettingsScreenState extends State<BackgroundSettingsScreen> {
  final _keepAliveService = BackgroundKeepAliveService();
  
  bool _isBatteryOptimized = false;
  bool _isAutoStartEnabled = false;
  bool _isTaskLocked = false;
  bool _hasXiaoAiConflict = false;
  bool _isLoading = true;
  
  @override
  void initState() {
    super.initState();
    _checkAllSettings();
  }
  
  Future<void> _checkAllSettings() async {
    setState(() => _isLoading = true);
    
    final battery = await _keepAliveService.checkBatteryOptimization();
    final autoStart = await _keepAliveService.checkAutoStart();
    final taskLock = await _keepAliveService.checkTaskLock();
    final xiaoAi = await _keepAliveService.checkXiaoAiConflict();
    
    setState(() {
      _isBatteryOptimized = battery;
      _isAutoStartEnabled = autoStart;
      _isTaskLocked = taskLock;
      _hasXiaoAiConflict = xiaoAi;
      _isLoading = false;
    });
  }
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('后台保活设置'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _checkAllSettings,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildProgressCard(),
                  const SizedBox(height: 16),
                  _buildBatteryOptimizationCard(),
                  const SizedBox(height: 12),
                  _buildAutoStartCard(),
                  const SizedBox(height: 12),
                  _buildTaskLockCard(),
                  if (_hasXiaoAiConflict) ...[
                    const SizedBox(height: 12),
                    _buildXiaoAiConflictCard(),
                  ],
                  const SizedBox(height: 24),
                  _buildTestButton(),
                ],
              ),
            ),
    );
  }
  
  // 各个卡片的构建方法...
}
```

### 3.2 创建可复用的设置卡片组件

**文件**: `lib/widgets/settings/setting_guide_card.dart`

通用的设置引导卡片组件，支持：
- 标题和描述
- 状态指示（已完成/未完成）
- 操作按钮（去设置/跳过）
- 展开/收起详细说明

### 3.3 在 SettingsScreen 中添加入口

**文件**: `lib/screens/settings_screen.dart`

在设置页面底部添加"后台保活设置"入口卡片，点击后跳转到 `BackgroundSettingsScreen`。

---

## 第四阶段：息屏录音测试与优化（0.5-1天）

### 4.1 完善 VoiceChatService 的通知栏

**文件**: `android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatService.kt`

改进通知栏显示，添加：
- 更清晰的图标和文本
- 点击通知返回应用的 Action
- 停止服务的 Action（可选）

### 4.2 增强 WakeLock 管理

**文件**: `android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatService.kt`

改进 WakeLock 的获取和释放逻辑：
- 在录音开始时获取 WakeLock
- 在录音结束后立即释放 WakeLock
- 避免长时间持有 WakeLock 导致耗电

### 4.3 添加息屏状态监听

**文件**: `lib/providers/recording_provider.dart`

在 RecordingProvider 中添加对息屏状态的监听，确保：
- 息屏时录音不被中断
- 解锁后 UI 状态正确同步

---

## 第五阶段：测试与文档（0.5天）

### 5.1 真机测试清单

在不同品牌设备上测试以下场景：

| 测试项 | MIUI | ColorOS | OriginOS | 原生 Android |
|--------|------|---------|----------|--------------|
| 锁屏按耳机键触发录音 | ✅ | ✅ | ✅ | ✅ |
| 录音过程中息屏 | ✅ | ✅ | ✅ | ✅ |
| 解锁后看到 AI 回复 | ✅ | ✅ | ✅ | ✅ |
| 电池优化白名单引导 | ✅ | ✅ | ✅ | ✅ |
| 自启动引导 | ✅ | ✅ | ✅ | ✅ |
| 多任务锁定引导 | ✅ | ✅ | ✅ | ✅ |
| 小爱冲突检测（MIUI） | ✅ | - | - | - |

### 5.2 更新文档

**文件**: `docs/plan/phase-05-background.md`

标记所有任务为已完成，并添加：
- 实际测试结果
- 遇到的问题及解决方案
- 用户反馈汇总

**文件**: `docs/mvp-plan.md`

更新 Phase 5 的状态为"✅ 已完成"。

---

## 关键技术点说明

### 1. 电池优化白名单检测原理

Android M (API 23) 引入了 Doze 模式和应用待机功能，会限制后台应用的活动。通过 `PowerManager.isIgnoringBatteryOptimizations()` 可以检测应用是否已被用户添加到白名单（即"不优化"状态）。

如果不在白名单中，可以通过发送 `ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` Intent 请求用户授权。该权限需要在 AndroidManifest.xml 中声明 `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`。

### 2. 自启动权限检测的局限性

Android 原生系统没有统一的"自启动权限"概念，这是各厂商 ROM 的定制功能。因此：
- 无法直接检测自启动开关是否打开
- 只能通过检查 BOOT_COMPLETED 广播接收器是否启用来间接判断
- 不同厂商的设置页面路径不同，需要通过 Intent 跳转到特定 Activity

### 3. 多任务锁定的不可检测性

大多数 ROM 不提供 API 来检测应用是否已在多任务界面被锁定。因此：
- `isTaskLocked()` 始终返回 false
- 主要依靠图文教程引导用户手动操作
- 部分 ROM（如 MIUI）可能通过私有 API 支持检测，但不稳定

### 4. 小爱冲突检测的实现

MIUI 系统中，小爱同学的耳机唤醒功能可能会抢占蓝牙按键事件。检测方法：
- 首先判断是否为 MIUI 设备（通过 `Build.BRAND` 或系统属性）
- 尝试读取系统属性 `persist.vendor.xiaoai.headset.wake` 或通过反射访问小爱设置
- 如果无法准确检测，默认认为存在冲突并引导用户检查

---

## 风险与应对

| 风险 | 概率 | 影响 | 应对措施 |
|------|------|------|----------|
| 某些 ROM 无法跳转到特定设置页 | 中 | 中 | 提供降级方案：跳转到应用详情页或通用设置页 |
| 电池优化检测在某些设备上不准确 | 低 | 低 | 即使检测为已通过，仍建议用户手动确认 |
| 自启动检测完全不可靠 | 高 | 中 | 不依赖检测结果，始终显示引导卡片 |
| 用户拒绝授予权限 | 中 | 高 | 提供详细的原因说明和替代方案提示 |
| 息屏后 Service 仍被杀死 | 低 | 高 | 结合白名单 + 自启动 + 多任务锁定三重保障 |

---

## 预期成果

完成后，用户将能够：
1. 在设置页面找到"后台保活设置"入口
2. 一键检测所有后台保活相关的设置状态
3. 根据引导完成电池优化白名单、自启动、多任务锁定等设置
4. 在 MIUI 设备上收到小爱冲突提醒
5. 在锁屏状态下正常使用蓝牙按键触发语音对话
6. 解锁后看到完整的 AI 回复内容

整个流程预计耗时 **3.5-5 天**，符合原计划的 2-3 天预估（考虑到纯原生方案的复杂性略有增加）。