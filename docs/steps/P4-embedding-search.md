# P4：向量检索（Embedding）

> 依赖：P2（记忆系统） | 触发：关键词搜索体验无法容忍时
> 数据库迁移：无 | 预估新增文件：2 | 预估修改文件：4
> ⚠️ 无架构差异，EmbeddingService 为独立新服务，按原计划执行

---

## 执行须知

- **主文档**：开始前阅读 `docs/feature-design.md` 第 5 章"记忆检索→阶段2：向量搜索"小节
- **步骤必须按序执行**：Step 1→2→3→4→5
- **此阶段可选**：如果关键词搜索体验可接受，可推迟实现
- **关键现有代码**：
  - `lib/services/memory_service.dart` — search() 当前用 LIKE 关键词搜索，需增加向量搜索分支
  - `lib/domain/models/settings.dart` — Settings 当前无 embedding 配置字段
  - `lib/providers/settings_provider.dart` — 需新增 embedding 配置读写
- **前置产出**：P2 的 Memories 表已有 embeddingJson 字段（nullable，当前为 null）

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
  final Dio _dio;

  Future<List<double>> embed(String text) async { /* ... */ }
  Future<List<List<double>>> embedBatch(List<String> texts) async { /* ... */ }
  bool get isConfigured => apiKey.isNotEmpty;
}
```

- OpenAI 兼容格式：POST `{baseUrl}/v1/embeddings`
- 支持 DeepSeek / SiliconFlow / 智谱 / 通义 / OpenAI

### Step 2：Embedding 配置 UI

**文件**：`lib/screens/settings/embedding_config_card.dart`（新建）

- 预设提供商下拉选择（自动填充地址+模型）
- API Key 输入
- 模型名输入（可手动改）
- 测试连接按钮

**文件**：`lib/domain/models/settings.dart`（修改）
- 新增 embedding 相关配置字段

**文件**：`lib/providers/settings_provider.dart`（修改）
- 新增 embedding 配置的读写

### Step 3：记忆写入时异步生成 Embedding

**文件**：`lib/services/memory_service.dart`（修改）

- storeMemories() 时，如果 EmbeddingService.isConfigured，异步调 embed()
- 结果存入 Memories.embeddingJson
- 不阻塞主流程

### Step 4：向量搜索实现

**文件**：`lib/services/memory_service.dart`（修改）

search() 方法增加向量搜索路径：
```dart
if (_embeddingService.isConfigured) {
  // 向量搜索：query embedding → cosine similarity → topK
} else {
  // 降级：关键词 LIKE 搜索
}
```

**Cosine Similarity 计算**：纯 Dart 实现，数据量千条级无需专业向量库。

### Step 5：DI 注册

**文件**：`lib/injection.dart`（修改）

```dart
getIt.registerSingleton<EmbeddingService>(EmbeddingService(
  baseUrl: settings.embeddingBaseUrl,
  apiKey: settings.embeddingApiKey,
  model: settings.embeddingModel,
));
```

---

## 测试

- EmbeddingService embed/embedBatch 测试
- Cosine similarity 计算测试
- 降级测试（未配置时回退到关键词搜索）

---

## 验证

```bash
dart format . && flutter analyze && flutter test
```
