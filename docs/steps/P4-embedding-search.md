# P4：向量检索（Embedding）

> 依赖：P2（记忆系统） | 触发：关键词搜索体验无法容忍时
> 数据库迁移：无 | 预估新增文件：2 | 预估修改文件：5
> ⚠️ 无架构差异，EmbeddingService 为独立新服务，按原计划执行

---

## 执行须知

- **主文档**：开始前阅读 `docs/feature-design.md` 第 5 章"记忆检索→阶段2：向量搜索"小节
- **步骤必须按序执行**：Step 1→2→3→4→5→6
- **此阶段可选**：如果关键词搜索体验可接受，可推迟实现
- **关键现有代码**：
  - `lib/services/memory_service.dart` — search() 当前用 LIKE 关键词搜索，需增加向量搜索分支；MemoryService 通过 `getIt<EmbeddingService>()` 按需获取（不通过构造函数注入，避免重建连锁影响）
  - `lib/domain/models/settings.dart` — Settings 当前无 embedding 配置字段，新增字段复用现有 `toMap()` / `fromMap()` / `copyWith()` 序列化机制
  - `lib/providers/settings_provider.dart` — 需新增 embedding 配置读写，**配置变更时触发 DI 重建 + 清空向量缓存**
  - `lib/injection.dart` — EmbeddingService 注册为 LazySingleton，**支持运行时重建**
- **前置产出**：P2 的 Memories 表已有 embeddingJson 字段（nullable，当前为 null）
- **embeddingJson 存储格式**：`{"m":"text-embedding-3-small","v":[0.1,0.2,...]}`，`m` 为模型名用于维度校验，`v` 为归一化后的向量数组（L2 normalized，搜索时直接点积即 cosine similarity）

---

## 目标

记忆检索升级为向量语义搜索，支持"时间线"搜到"时间设定"等语义相似场景。

---

## 步骤清单

### Step 1：EmbeddingService

**文件**：`lib/services/embedding_service.dart`（新建）

```dart
class EmbeddingService {
  final String baseUrl;
  final String apiKey;
  final String model;
  final String endpoint; // 完整 endpoint 路径，如 /v1/embeddings 或 /api/paas/v4/embeddings
  final Dio _dio;

  Future<List<double>> embed(String text) async { /* ... */ }
  Future<List<List<double>>> embedBatch(List<String> texts, {int pageSize = 20}) async { /* ... */ }
  bool get isConfigured => apiKey.isNotEmpty;
  int? _cachedDimension;
  int? get dimension => _cachedDimension;
}
```

- OpenAI 兼容格式：POST `{baseUrl}{endpoint}`
- 各提供商 endpoint 路径不同，**由预设配置提供，不硬拼接**：

| 提供商 | endpoint |
|--------|----------|
| OpenAI / DeepSeek / SiliconFlow / 通义 | `/v1/embeddings` |
| 智谱 | `/api/paas/v4/embeddings` |

- `embedBatch()` 自动按 `pageSize` 分页，避免单次请求过大
- 首次成功 embed 后记录向量维度到 `_cachedDimension`，后续请求校验维度一致

### Step 2：Embedding 配置 UI + 序列化

**文件**：`lib/screens/settings/embedding_config_card.dart`（新建）

- 预设提供商下拉选择（自动填充 baseUrl + endpoint + model）
- API Key 输入
- 模型名输入（可手动改）
- 测试连接按钮
- **一键补算**：为 embeddingJson 为 null 的已有记忆批量生成 embedding（显示进度）

**文件**：`lib/domain/models/settings.dart`（修改）

新增 4 个 embedding 配置字段，**复用现有 toMap() / fromMap() / copyWith() 序列化机制**（与 deepseekApiKey 等字段一致，存入同一个 JSON blob）：

| 字段 | 类型 | 默认值 |
|------|------|--------|
| `embeddingBaseUrl` | String | `''` |
| `embeddingApiKey` | String | `''` |
| `embeddingModel` | String | `''` |
| `embeddingEndpoint` | String | `'/v1/embeddings'` |

**文件**：`lib/providers/settings_provider.dart`（修改）

- 新增 `updateEmbeddingConfig(String baseUrl, String apiKey, String model, String endpoint)` 方法
- 序列化走现有 `toMap()` / `fromMap()` 通道，无需新增独立 SecureStorage key
- **配置变更联动**：`updateEmbeddingConfig()` 末尾依次调用：
  1. `rebuildEmbeddingService(settings)` — 重建 EmbeddingService
  2. `getIt<MemoryService>().clearEmbeddingCache()` — 清空向量缓存

### Step 3：记忆写入时异步生成 Embedding

**文件**：`lib/services/memory_service.dart`（修改）

- `storeMemories()` 时，如果 `getIt<EmbeddingService>().isConfigured`，异步调 `_embedAndSave()`
- **文本截断**：embedding 模型有 token 上限，`_embedAndSave()` 对长文本取前 2048 字符后再调 embed()
- `_embedAndSave()` 容错策略：
  - **成功**：将 `{"m": model, "v": normalizedEmbedding}` JSON 写入 `embeddingJson`（`v` 经 L2 归一化）
  - **失败**（网络/超时/维度不匹配）：静默失败，`embeddingJson` 保持 null，日志记录错误
  - **并发安全**：每条记忆的 embed 独立执行，无共享可变状态，无需加锁
- 不阻塞主流程（fire-and-forget，用 `unawaited()` 标注）

### Step 4：向量搜索实现

**文件**：`lib/services/memory_service.dart`（修改）

`search()` 方法增加向量搜索路径：
```dart
final embeddingService = getIt<EmbeddingService>();
if (embeddingService.isConfigured) {
  // 向量搜索：query embedding → 过滤维度匹配的记忆 → dot product（已归一化）→ topK
} else {
  // 降级：关键词 LIKE 搜索
}
```

**搜索计算**：向量已 L2 归一化存储，cosine similarity = dot product，无需再除模长。

**维度校验**：
- 搜索时解析 embeddingJson，提取 `m` 和 `v`
- 如果 `m` 与当前 `embeddingService.model` 不一致，跳过该条记忆（维度可能不匹配）
- 如果 `v.length` 与 `embeddingService.dimension` 不一致，跳过该条记忆
- 维度校验失败的条目不计入 topK，但不删除，留待用户手动补算

**向量缓存**：
- MemoryService 内部持有 `List<(String id, List<double> vec)>?` 缓存（null 表示未加载）
- 首次向量搜索时从 DAO 加载所有 embeddingJson 非 null 的记忆，解析并缓存
- 新记忆写入 embedding 后自动追加缓存
- `clearEmbeddingCache()` 方法将缓存置 null，下次搜索时重新加载
- 缓存失效由 SettingsProvider 联动触发（见 Step 2）

### Step 5：DI 注册 + 运行时重建

**文件**：`lib/injection.dart`（修改）

```dart
getIt.registerLazySingleton<EmbeddingService>(() => EmbeddingService(
  baseUrl: settings.embeddingBaseUrl,
  apiKey: settings.embeddingApiKey,
  model: settings.embeddingModel,
  endpoint: settings.embeddingEndpoint,
));

void rebuildEmbeddingService(AppSettings settings) {
  getIt.resetLazySingleton<EmbeddingService>();
  // registerLazySingleton 已在初始化时注册，reset 后下次访问自动重建
}
```

### Step 6：批量补算已有记忆

**文件**：`lib/services/memory_service.dart`（修改）

新增 `rebuildAllEmbeddings()` 方法：
- 查询所有 `embeddingJson == null` 的记忆
- 按 `pageSize=20` 分批调用 `embedBatch()`
- 每批完成后写入数据库，返回进度 `(done, total)`
- 失败条目跳过，继续下一批
- UI 层通过 Stream/Callback 展示进度

**文件**：`lib/database/daos/memory_dao.dart`（修改）

- 新增 `selectWithoutEmbedding()` 查询方法
- 新增 `updateEmbeddingJson(String id, String json)` 更新方法

---

## 测试

- EmbeddingService embed/embedBatch 测试（含分页逻辑）
- EmbeddingService 维度缓存与校验测试
- EmbeddingService endpoint 路径测试（不同提供商）
- Cosine similarity / dot product 计算测试（含归一化验证）
- 降级测试（未配置时回退到关键词搜索）
- 维度不匹配跳过测试（模型变更后旧向量被跳过）
- embeddingJson 为 null 的记忆被搜索跳过测试
- 长文本截断测试（超 2048 字符被截断后再 embed）
- AppSettings embedding 字段 toMap/fromMap/copyWith 测试
- SettingsProvider updateEmbeddingConfig 触发 DI 重建 + 缓存清空测试
- MemoryService 向量缓存生命周期测试（加载/追加/清空）
- rebuildAllEmbeddings 分页与失败跳过测试

---

## 验证

```bash
dart format . && flutter analyze && flutter test
```
