# P7：公共目录直存

> 依赖：P0（文档操作） | 优先级：最后但必须做
> 数据库迁移：无 | 预估新增文件：2 | 预估修改文件：6
> ⚠️ 无架构差异，存储路径服务是独立新功能，按原计划执行。注意当前 AppDatabase 使用 LazyDatabase 初始化，路径切换需适配其实现。

---

## 执行须知

- **主文档**：开始前阅读 `docs/feature-design.md` 第 9 章（用户资产持久化），重点看权限门槛处理
- **步骤必须按序执行**：Step 1→2→3→4→5→6→7→8
- **Step 6（数据迁移）最复杂**：需充分测试内部→公共迁移+反向迁移
- **关键现有代码**：
  - `lib/database/database.dart` — 当前数据库路径使用默认 Drift 路径，需改为可配置
  - `lib/utils/document_path_resolver.dart` — 当前文档路径基于 app 内部目录
  - `android/app/src/main/kotlin/com/zlj/voicechat_app/MainActivity.kt` — 当前已有 4 个 MethodChannel，新增 public_dir channel
  - `android/app/src/main/AndroidManifest.xml` — 当前权限声明
- **前置产出**：P0 的 DocumentService + DocumentPathResolver 是路径切换的核心修改点

---

## 步骤清单

### Step 1：Kotlin 端获取公共目录路径

**文件**：`android/app/src/main/kotlin/com/zlj/voicechat_app/MainActivity.kt`（修改）

新增 MethodChannel：`com.zlj.voicechat/public_dir`

```kotlin
MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.zlj.voicechat/public_dir")
  .setMethodCallHandler { call, result ->
    when (call.method) {
      "getPublicStorageDir" -> {
        val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS)
        val appDir = File(dir, "VoiceChat")
        appDir.mkdirs()
        result.success(appDir.absolutePath)
      }
      "isExternalStorageManager" -> {
        result.success(Environment.isExternalStorageManager())
      }
      "requestAllFilesAccess" -> {
        val intent = Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)
        startActivity(intent)
        result.success(null)
      }
    }
  }
```

### Step 2：Dart 端路径服务

**文件**：`lib/services/storage_path_service.dart`（新建）

```dart
class StoragePathService {
  final MethodChannel _channel = const MethodChannel('com.zlj/voicechat/public_dir');

  Future<String?> getPublicStorageDir() async { /* ... */ }
  Future<bool> isExternalStorageManager() async { /* ... */ }
  Future<void> requestAllFilesAccess() async { /* ... */ }

  // 内部存储路径（默认，无需权限）
  Future<String> getInternalStorageDir() async {
    final dir = await getApplicationDocumentsDirectory();
    return dir.path;
  }
}
```

### Step 3：权限适配

**文件**：`android/app/src/main/AndroidManifest.xml`（修改）

```xml
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" />
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" />
<uses-permission android:name="android.permission.MANAGE_EXTERNAL_STORAGE" />

<!-- Android 10 兼容 -->
<application android:requestLegacyExternalStorage="true" ...>
```

### Step 4：存储策略选择

**文件**：`lib/domain/models/settings.dart`（修改）

新增 `usePublicStorage` 布尔设置（默认 false）。

**文件**：`lib/providers/settings_provider.dart`（修改）

### Step 5：数据库路径切换

**文件**：`lib/database/database.dart`（修改）

- 根据 settings.usePublicStorage 选择数据库文件路径
- 公共目录：`{publicDir}/voicechat.db`
- 内部目录：默认 Drift 路径

```dart
AppDatabase() : super(_openDatabase());

static LazyDatabase _openDatabase() {
  return LazyDatabase(() async {
    final pathService = getIt<StoragePathService>();
    final usePublic = getIt<SettingsProvider>().usePublicStorage;
    final dbPath = usePublic
        ? '${await pathService.getPublicStorageDir()}/voicechat.db'
        : await _getInternalDbPath();
    return NativeDatabase.file(File(dbPath));
  });
}
```

### Step 6：数据迁移

**文件**：`lib/services/data_migration_service.dart`（新建）

**流程**：
1. 检测内部目录有数据 + 公共目录无数据 → 提示迁移
2. 复制数据库文件到公共目录
3. 复制 projects/ 目录到公共目录
4. 验证复制成功 → 更新 settings.usePublicStorage = true
5. 下次启动使用公共目录

**也支持反向迁移**（公共 → 内部）。

### Step 7：设置页 UI

**文件**：`lib/screens/settings_screen.dart`（修改）

新增"数据存储"卡片：
- 当前存储位置（内部/公共）
- "迁移到公共目录"按钮（触发权限请求+数据迁移）
- 说明文字："公共目录可防止卸载丢失数据，文档可在文件管理器中查看"

### Step 8：文档路径统一

**文件**：`lib/utils/document_path_resolver.dart`（修改）

- 根据 settings.usePublicStorage 返回对应的文档根目录
- 公共目录：`{publicDir}/projects/{projectId}/`
- 内部目录：`{internalDir}/projects/{projectId}/`

---

## 涉及的现有文件清单

| 文件 | 改动类型 |
|------|---------|
| `android/.../MainActivity.kt` | 新增 MethodChannel |
| `android/.../AndroidManifest.xml` | 新增权限 |
| `lib/database/database.dart` | 路径切换逻辑 |
| `lib/utils/document_path_resolver.dart` | 路径切换逻辑 |
| `lib/injection.dart` | DI 注册 |
| `lib/screens/settings_screen.dart` | UI |

---

## 测试

- StoragePathService 单元测试
- 数据迁移流程测试（内部→公共）
- 数据库路径切换测试
- 权限检测测试

---

## 验证

```bash
dart format . && flutter analyze && flutter test
# 手动测试：卸载app → 重装 → 数据是否恢复
```
