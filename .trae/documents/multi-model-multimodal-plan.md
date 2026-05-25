# 多厂家多模型 + 多模态支持 - 实施计划（修订版）

## 总体架构

```
用户切换模型 → ChatAppBar 标题栏点击
  ↓
SettingsProvider.currentModel 更新
  ↓
PlusMenu 根据 supportsMultimodal 决定是否显示拍照/相册/文件
  ↓
用户选择图片/文件 → ChatScreen 处理 → 带 ContentPart 发送给 LlmClient
  ↓
聊天气泡渲染图片/文件
```

## 一、数据库改造（新增 ProviderConfigs 表）

### 1.1 新建 `provider_configs` 表（`tables.dart`）

```dart
@DataClassName('ProviderConfigRow')
class ProviderConfigs extends Table {
  TextColumn get id => text()();         // 唯一ID
  TextColumn get name => text()();        // 厂商名, e.g. "DeepSeek"
  TextColumn get baseUrl => text()();     // API地址
  TextColumn get apiKey => text()();      // API Key
  TextColumn get modelIdsJson => text()(); // 支持的模型ID列表, JSON数组
  DateTimeColumn get createdAt => dateTime().named('created_at')();
}
```

### 1.2 注册到 `AppDatabase`（`database.dart`）

- 在 `@DriftDatabase(tables: [...])` 中添加 `ProviderConfigs`
- `schemaVersion` 从17改为18
- 在 `onUpgrade` 的 `from < 18` 中添加 `await m.createTable(providerConfigs)`

### 1.3 Messages 表新增 media 列（`tables.dart`）

```dart
TextColumn get mediaJson => text().named('media_json').nullable()();
```

- 迁移：`ALTER TABLE messages ADD COLUMN media_json TEXT`
- `schemaVersion` 从18改为19

## 二、数据模型变更

### 2.1 新增 `ProviderConfig` 领域模型（`lib/domain/models/provider_config.dart`）

```dart
class ProviderConfig {
  final String id;
  final String name;
  final String baseUrl;
  final String apiKey;
  final List<String> modelIds;
}
```

### 2.2 新增 `MediaAttachment` 模型（`lib/domain/models/media_attachment.dart`）

```dart
class MediaAttachment {
  final String type;       // 'image' | 'file'
  final String data;       // base64编码或本地文件路径
  final String? mediaType; // MIME类型
  final String? filename;  // 文件名
}
```

### 2.3 修改 `ModelInfo`（`model_registry.dart`）

新增字段：
- `providerId`（厂商ID，如 `"deepseek"`）
- `baseUrl`（默认API地址）
- `supportsMultimodal`（是否支持多模态）

### 2.4 修改 `ChatMessage`（`message.dart`）

新增 `List<MediaAttachment> media` 字段
`toLLMMessage()` 方法需改造以支持多模态

### 2.5 修改 `AppSettings`（`settings.dart`）

- 移除 `deepseekApiKey` 字段
- `model` 保持（当前选中的模型ID）
- 不需要将 Provider 列表存在 settings 里（改用数据库）

### 2.6 修改 `SettingsProvider`

- 移除 `get apiKey`、`setApiKey()`
- 新增 `getApiKeyForModel(modelId)`：从 ProviderConfig DAO 查询
- 新增 `currentModel` getter/setter
- `hasApiKey` 改为查询数据库是否有 ProviderConfig
- 保持 `model` 字段在 `AppSettings` 中持久化

## 三、新建 ProviderConfig DAO（`lib/database/daos/provider_config_dao.dart`）

CRUD 方法：
- `getAll()` → `List<ProviderConfig>`
- `getById(id)` → `ProviderConfig?`
- `insert(config)`
- `update(config)`
- `delete(id)`
- `getByModelId(modelId)`：找到包含该模型ID的 Provider

## 四、模型注册表扩展（`model_registry.dart`）

```dart
// 现有模型
'deepseek-v4-flash': ModelInfo(
  id: 'deepseek-v4-flash',
  displayName: 'DeepSeek V4 Flash',
  providerId: 'deepseek',
  baseUrl: 'https://api.deepseek.com/v1',
  maxContextTokens: 1000000,
  maxOutputTokens: 384000,
  supportsCache: true,
  supportsMultimodal: false,
),
'deepseek-v4-pro': ModelInfo(
  id: 'deepseek-v4-pro',
  displayName: 'DeepSeek V4 Pro',
  providerId: 'deepseek',
  baseUrl: 'https://api.deepseek.com/v1',
  maxContextTokens: 1000000,
  maxOutputTokens: 384000,
  supportsCache: true,
  supportsMultimodal: false,
),
```

新增辅助方法：
- `getAvailableModels(List<ProviderConfig> providers)` → 获取已配置 API Key 的所有模型
- `supportsMultimodal(modelId)` → 返回 `bool`

## 五、设置页面改造

### 5.1 修改 `SettingsLlmScreen`

- 用 `ProviderConfigDao` 读取所有 Provider 列表
- 每个 Provider 用卡片展示：厂商名、Base URL、API Key（带切换可见性）、状态标记
- 底部"添加厂商"按钮 → 弹窗填写：厂商名、Base URL、API Key
- 添加时自动关联 `ModelRegistry` 中同 `providerId` 的模型
- 支持删除 Provider（需确认）

### 5.2 改造 `DeepseekConfigCard` → `ProviderConfigCard`

通用化：接受 ProviderConfig 对象和 CRUD 回调

### 5.3 注入 ProviderConfigDao

- `lib/injection.dart` 中注册 `ProviderConfigDao`
- 在 `configureDependencies` 中添加

## 六、聊天标题栏改造（ChatAppBar）

### 6.1 两行布局

```dart
Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    Text(chat.title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
    Text(modelName, style: TextStyle(fontSize: 11, color: Colors.blue)),
  ],
)
```

### 6.2 点击标题弹出模型切换菜单

- 整个标题区域作为 InkWell/GestureDetector
- 点击弹出 PopupMenuButton 或 showMenu
- 菜单项：列出所有已配置 API Key 的模型（模型名 + 厂商名）
- 选中后更新 SettingsProvider.currentModel

### 6.3 修改 ChatScreen

- 从 SettingsProvider 获取当前 model
- 从 ProviderConfigDao 获取对应的 API Key
- 传给 ChatRepository.setApiKey() 或 chatProvider

## 七、底部聊天框多模态改造

### 7.1 添加 `image_picker` 依赖到 `pubspec.yaml`

```yaml
  image_picker: ^1.1.0
```

( `file_picker` 已在依赖中 )

### 7.2 修改 `PlusMenu`

接收 `supportsMultimodal` 参数。若为 `true`，在顶部新增三个按钮：

- **拍照** → `onCameraCapture` 回调
- **相册** → `onImagePicker` 回调  
- **文件** → `onFilePicker` 回调

这些按钮显示在"联网搜索"和"深度思考"之上。

### 7.3 修改 `VoiceComposer` / `ChatComposer`

透传 `supportsMultimodal` 和三个回调参数。

### 7.4 `ChatScreen` 添加图片/文件选择逻辑

```dart
Future<void> _pickImageFromCamera() async {
  final image = await ImagePicker().pickImage(source: ImageSource.camera);
  if (image != null) {
    final bytes = await image.readAsBytes();
    final base64 = base64Encode(bytes);
    // 发送多模态消息
    await sendMultimodalMessage(
      text: '',
      media: [MediaAttachment(type: 'image', data: base64, mediaType: 'image/jpeg')],
    );
  }
}
```

类似实现 `_pickImageFromGallery()`、`_pickFile()`

## 八、LLM Client 多模态发送

### 8.1 消息构建改造（`message.dart`）

`buildApiContextMessages` 中，对于带 media 的用户消息改为：

```dart
if (msg.media.isNotEmpty) {
  final parts = <ContentPart>[
    ContentPart.text(msg.content),
    for (final m in msg.media)
      if (m.type == 'image')
        ContentPart.imageBase64(data: m.data, mediaType: m.mediaType!),
      else if (m.type == 'file')
        ContentPart.fileData(data: m.data, mediaType: m.mediaType!, filename: m.filename),
  ];
  messages.add(oai.ChatMessage.user(parts));
} else {
  messages.add(oai.ChatMessage.user(msg.content));
}
```

### 8.2 修改 ChatRepository

新增 `sendMultimodalMessage()` 或扩展 `chatStreamWithTools()` 接收 media 参数。

### 8.3 修改 ChatProvider.sendMessage

新增 `List<MediaAttachment>? media` 可选参数，构建用户消息时附加 media。

## 九、聊天气泡显示图片

### 9.1 chat_message_list.dart 中改造

在 `buildMessageContent` 中：

```dart
// 在 contentWidget 之前或之后
if (domainMsg?.media.isNotEmpty == true) {
  for (final media in domainMsg!.media) {
    if (media.type == 'image') {
      // 显示图片: Image.memory(base64Decode(media.data))
    }
  }
}
```

用户消息（isSentByMe）和助手消息可能需要不同的展示方式。通常用户发送的图片显示在气泡内。

### 9.2 MessageRow 持久化

保存消息时，将 `mediaJson` 写入 Messages 表。
读取消息时，解析 `mediaJson` 到 `List<MediaAttachment>`。

## 十、注入与初始化

### 10.1 `injection.dart` 更新

```dart
getIt.registerSingleton<ProviderConfigDao>(
  ProviderConfigDao(getIt<AppDatabase>()),
);
```

### 10.2 `InjectedProviders` 不需要额外 Provider

ProviderConfigDao 只在 SettingScreen 和 ChatScreen 中通过 getIt 直接使用。

## 十一、实施步骤（按顺序）

| # | 任务 | 文件 |
|---|------|------|
| 1 | 数据库：新建 ProviderConfigs 表 | `tables.dart`、`database.dart` |
| 2 | 数据库：Messages 表新增 media_json 列 | `tables.dart`、`database.dart` |
| 3 | 新模型：ProviderConfig、MediaAttachment | `provider_config.dart`、`media_attachment.dart` |
| 4 | 新模型：ModelInfo 扩展 | `model_registry.dart` |
| 5 | 新 DAO：ProviderConfigDao | `provider_config_dao.dart` |
| 6 | 修改：ChatMessage 添加 media 字段 | `message.dart` |
| 7 | 修改：AppSettings / SettingsProvider | `settings.dart`、`settings_provider.dart` |
| 8 | 修改：设置页面动态厂商配置 | `settings_llm_screen.dart`、`provider_config_card.dart` |
| 9 | 修改：ChatAppBar 两行+模型切换 | `chat_app_bar.dart` |
| 10 | 修改：PlusMenu 多模态按钮 | `plus_menu.dart` |
| 11 | 修改：VoiceComposer/ChatComposer 透传 | `voice_composer.dart`、`chat_composer.dart` |
| 12 | 修改：ChatScreen 图片/文件选择 | `chat_screen.dart` |
| 13 | 修改：LlmClient/消息构建多模态 | `llm_client.dart`、`message.dart`、`chat_stream.dart` |
| 14 | 修改：聊天气泡显示图片 | `chat_message_list.dart` |
| 15 | 注入：依赖注册 | `injection.dart` |
| 16 | 验证：dart format + flutter analyze + flutter test | — |

## 十二、需要新增的依赖

```yaml
  image_picker: ^1.1.0  # 拍照和相册选择
```

（`file_picker: ^8.0.0` 已在依赖中）

## 十三、涉及的文件清单

### 新建文件
- `lib/domain/models/provider_config.dart`
- `lib/domain/models/media_attachment.dart`
- `lib/database/daos/provider_config_dao.dart`
- `lib/widgets/model_selector_dropdown.dart`（可选，也可直接内嵌到 ChatAppBar）
- `lib/screens/settings/provider_config_card.dart`

### 修改文件
- `lib/database/tables.dart`
- `lib/database/database.dart`
- `lib/domain/models/settings.dart`
- `lib/domain/models/message.dart`
- `lib/config/model_registry.dart`
- `lib/providers/settings_provider.dart`
- `lib/injection.dart`
- `lib/screens/settings/settings_llm_screen.dart`
- `lib/screens/chat_screen.dart`
- `lib/screens/chat/chat_app_bar.dart`
- `lib/screens/chat/chat_message_list.dart`
- `lib/screens/chat/chat_composer.dart`
- `lib/widgets/voice_composer.dart`
- `lib/widgets/voice_composer/plus_menu.dart`
- `lib/services/llm_client.dart`
- `lib/data/repositories/chat_repository.dart`
- `lib/data/repositories/chat_repository/chat_stream.dart`
- `lib/providers/chat_provider/chat_messages_mixin.dart`
- `pubspec.yaml`