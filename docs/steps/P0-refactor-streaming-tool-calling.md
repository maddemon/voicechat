# P0 改造：流式 Tool Calling 循环 + openai_dart 引入

> 目标：将当前的"同步probe→执行工具→流式回复"架构，改造为"流式多轮 tool calling 循环"，引入 openai_dart 替换手搓 Dio+SSE 解析。
> 前置：P0-document-tools.md 中的 Step 1-4 已完成（DocumentService / DiffService / Tool 定义 / DI 注册）
> 预估修改文件：11 | 预估删除文件：3 | 预估新增文件：6

---

## 一、问题诊断

### 1.1 当前架构缺陷

| # | 缺陷 | 位置 | 影响 |
|---|------|------|------|
| D1 | Probe 同步阻塞（stream:false） | chat_stream.dart:139 | 用户发消息后"卡住"，无反馈 |
| D2 | 单轮 tool calling | chat_stream.dart:149-171 | LLM 只能一次决定调工具，无法"思考→读取→再思考→修改" |
| D3 | 非标准 tool 消息格式 | chat_stream.dart:161-164 | 用 system 消息 hack 注入工具结果，DeepSeek API 可能不兼容 |
| D4 | 手搓 SSE 解析 | llm_service.dart:80-120 | 脆弱，未处理流式 tool_calls 分片拼装 |
| D5 | ToolAgent 命名歧义 | tool_agent.dart | 不是 Agent（无循环/推理），只是 Tool 执行器 |
| D6 | 深度思考与 tools 互斥 | llm_service.dart:152 | probe 阶段强制关闭深度思考，LLM 在无推理能力的情况下决定是否调工具 |
| D7 | 无 tool calling 测试 | test/ | 核心路径零覆盖 |
| D8 | default 项目禁用工具 | chat_messages_mixin.dart:149 | 无主题聊天无法搜索/存文档，浪费最常用的 web_search |

### 1.2 当前数据流

```
用户消息
  → ChatMessagesMixin.sendMessage()
    → ChatRepository.chatStreamWithTools()
      → ChatStreamMixin.chatStreamWithTools()
        → [同步] LlmService.chatWithTools(stream:false)     ← D1: 阻塞
        → LlmService.parseToolCalls()
        → ToolAgent.executeToolCalls()                       ← D5: 命名歧义
        → 注入 system hack 消息                              ← D3: 非标准
        → [流式] LlmService.chatStream()                     ← D2: 单轮
      → Stream<String> → Provider → UI
```

### 1.3 改造后数据流

```
用户消息
  → ChatMessagesMixin.sendMessage()
    → ChatRepository.chatStreamWithTools()
      → ChatStreamMixin.chatStreamWithTools()
        → for round in 0..maxRounds:                         ← 修复D2: 多轮循环
          → [流式] LlmClient.chatStream(tools:)              ← 修复D1,D4: 流式+库
            → yield TextTokenEvent(thinking/content) → UI 实时显示
            → yield ToolCallsEvent (流结束时)
          → if ToolCallsEvent:
            → ToolExecutor.execute()                         ← 修复D5: 重命名
            → 注入 ChatMessage.assistant(toolCalls:)         ← 修复D3: 标准格式
            → 注入 ChatMessage.tool(toolCallId:, content:)
            → continue 循环
          → else: break
      → Stream<String> → Provider → UI
```

---

## 二、引入 openai_dart

### 2.1 选型理由

| 维度 | openai_dart v5.0.0 | 当前手搓 |
|------|-------------------|---------|
| 流式 tool_calls 拼装 | ChatStreamAccumulator 自动按 index 拼装 | 不支持 |
| DeepSeek reasoning_content | accumulator.reasoningContent 原生支持 | 手搓 delta.reasoning_content |
| 标准消息格式 | ChatMessage.assistant(toolCalls:) / ChatMessage.tool() | Map<String, String> hack |
| 类型安全 | 全链路类型化 | Map<String, dynamic> 手动取值 |
| 重试/错误 | RetryPolicy + ApiException 子类 | 无 |
| reasoning_effort | ChatCompletionCreateRequest(reasoningEffort:) | 手搓 extra_body |

### 2.2 DeepSeek 兼容性

openai_dart 支持 OpenAI 兼容 API，改 baseUrl 即可：

```dart
final client = OpenAIClient(
  config: OpenAIConfig(
    baseUrl: 'https://api.deepseek.com/v1',  // 必须带 /v1
    authProvider: ApiKeyProvider(apiKey),
  ),
);
```

> **注意**：openai_dart 的 `OpenAIConfig.baseUrl` 默认值为 `https://api.openai.com/v1`（带 `/v1`），不会自动追加。DeepSeek 的兼容端点同样需要带 `/v1`。

关键兼容点：
- reasoningContent：ChatStreamAccumulator 文档标注 "DeepSeek R1 / vLLM only" ✅
- reasoningEffort：ChatCompletionCreateRequest 原生支持 ✅
- 流式 delta.tool_calls：ChatStreamAccumulator 自动拼装 ✅
- ChatMessage.tool(toolCallId:, content:)：DeepSeek 支持 ✅

### 2.3 不替换的部分

- SearchService — 继续用 Dio（搜索不是 OpenAI 兼容 API）
- PromptPolishService — 同步调用，可后续迁移，本次不动
- AsrService — 讯飞 API，无关
- DocumentService / DiffService — 纯文件 I/O，无关

---

## 三、步骤清单

### Step 1：添加 openai_dart 依赖

**文件**：pubspec.yaml（修改）

```yaml
dependencies:
  openai_dart: ^5.0.0
```

**验证**：flutter pub get

---

### Step 2：新建 LlmClient 封装层

**文件**：lib/services/llm_client.dart（新建）

**职责**：封装 openai_dart 的 OpenAIClient，提供项目所需的高级 API。

**为什么不直接用 OpenAIClient？**
- 隔离第三方库，未来换库只改这一层
- 封装 DeepSeek 特有逻辑（baseUrl、reasoning 配置）
- 统一错误处理（ApiException → AppException）
- 需要抽象接口才能用 @GenerateMocks 生成 mock

**import 消歧义**：openai_dart 也有 ChatMessage，用 alias 区分：
```dart
import 'package:openai_dart/openai_dart.dart' as oai;
// 项目内 ChatMessage 保持原名
// openai_dart 的类型用 oai.ChatMessage, oai.Tool, oai.ToolCall 等
```

**接口设计**（抽象接口 + 实现，支持 @GenerateMocks）：

```dart
// 抽象接口
abstract class LlmClientBase {
  Stream<StreamEvent> chatStream({
    required List<oai.ChatMessage> messages,
    required String model,
    List<oai.Tool>? tools,
    double? temperature,
    bool deepThinkingEnabled = false,
  });

  Future<String> chatSync({
    required List<oai.ChatMessage> messages,
    required String model,
    double temperature = 0.7,
  });

  void updateApiKey(String apiKey);
  void close();
}

// 实现
class LlmClient implements LlmClientBase {
  oai.OpenAIClient _client;
  LlmClient({required String apiKey, String? baseUrl});
  // ...
}
```

**核心实现——chatStream**：

```dart
// 流式事件类型（LlmClient 封装层自定义，不是 openai_dart 的类）
sealed class StreamEvent {}

class TextTokenEvent extends StreamEvent {
  final String token;
  final bool isReasoning;
  TextTokenEvent(this.token, {this.isReasoning = false});
}

class ToolCallsEvent extends StreamEvent {
  final List<CompletedToolCall> toolCalls;
  ToolCallsEvent(this.toolCalls);
}

class CompletedToolCall {
  final String id;
  final String name;
  final String arguments;
  CompletedToolCall({required this.id, required this.name, required this.arguments});
}

// LlmClient.chatStream 实现
Stream<StreamEvent> chatStream({...}) async* {
  final request = ChatCompletionCreateRequest(
    model: model,
    messages: messages,
    tools: (tools != null && tools.isNotEmpty) ? tools : null,
    temperature: deepThinkingEnabled ? null : temperature,
    reasoningEffort: deepThinkingEnabled ? ReasoningEffort.high : null,
  );

  final stream = _client.chat.completions.createStream(request);
  final accumulator = ChatStreamAccumulator();
  var prevReasoningLen = 0;

  await for (final event in stream) {
    accumulator.add(event);

    // 实时 yield content token
    if (event.textDelta case final t?) {
      yield TextTokenEvent(t, isReasoning: false);
    }

    // reasoning delta：如果 event 不直接暴露，则从 accumulator 差量获取
    final currentReasoning = accumulator.reasoningContent;
    if (currentReasoning.length > prevReasoningLen) {
      final delta = currentReasoning.substring(prevReasoningLen);
      prevReasoningLen = currentReasoning.length;
      yield TextTokenEvent(delta, isReasoning: true);
    }
  }

  // 流结束，检查 tool_calls
  if (accumulator.hasToolCalls) {
    yield ToolCallsEvent(
      accumulator.toolCalls.map((tc) => CompletedToolCall(
        id: tc.id,
        name: tc.function.name,
        arguments: tc.function.arguments,
      )).toList(),
    );
  }
}
```

**核心实现——chatSync**：

```dart
Future<String> chatSync({...}) async {
  final response = await _client.chat.completions.create(
    ChatCompletionCreateRequest(
      model: model,
      messages: messages,
      temperature: temperature,
    ),
  );
  return response.text;
}
```

---

### Step 3：拆分 ToolAgent → ToolDefinitions + ToolExecutor

**删除文件**：lib/services/tool_agent.dart

**新建文件**：lib/services/tool_definitions.dart

工具可用矩阵（修复 D8：所有项目均可使用工具，不再区分 default）：

| 工具 | default 项目 | 有主题项目 | 条件 |
|------|:-----------:|:---------:|------|
| web_search | ✅ | ✅ | searchEnabled |
| create_document | ✅ | ✅ | 无 |
| summarize_to_document | ✅ | ✅ | 无 |
| list_documents | ✅ | ✅ | 无 |
| read_document | 有文档时 | ✅ | 项目下有文档 |
| update_document | 有文档时 | ✅ | 项目下有文档 |

```dart
class ToolDefinitions {
  static List<Tool> getEnabledTools(Project project, {required bool searchEnabled}) {
    final tools = <Tool>[];

    // web_search: 最常用，所有项目都启用
    if (searchEnabled) {
      tools.add(webSearchTool);
    }

    // 写工具：所有项目都启用（包括 default）
    // 用户在无主题聊天时说"存下来"/"整理成文档"也能用
    tools.addAll([
      createDocumentTool,
      summarizeToDocumentTool,
      listDocumentsTool,
    ]);

    // 读/改工具：需要项目下有文档
    if (project.documents.isNotEmpty) {
      tools.addAll([readDocumentTool, updateDocumentTool]);
    }

    return tools;
  }

  static Tool get readDocumentTool => Tool.function(
    name: 'read_document',
    description: '阅读参考文档的完整内容。当用户询问文档的细节、或需要查阅某份参考文档的全文才能准确回答时，调用此函数。',
    parameters: {
      'type': 'object',
      'properties': {
        'filename': {'type': 'string', 'description': '参考文档的文件名'},
      },
      'required': ['filename'],
    },
  );

  static List<Tool> get writeDocumentTools => [
    createDocumentTool,
    updateDocumentTool,
    listDocumentsTool,
    summarizeToDocumentTool,
  ];

  // ... 其余工具定义同当前，但改为 Tool.function() 格式
}
```

**新建文件**：lib/services/tool_executor.dart

```dart
// 抽象接口（支持 @GenerateMocks）
abstract class ToolExecutorBase {
  Future<List<ToolExecutionResult>> execute(
    Project project,
    List<CompletedToolCall> toolCalls,
  );
  String buildReport(List<ToolExecutionResult> results);
}

// 实现
class ToolExecutor implements ToolExecutorBase {
  final SearchService _searchService;
  final DocumentService _documentService;
  final ProjectRepository _projectRepository;

  ToolExecutor({
    required SearchService searchService,
    required DocumentService documentService,
    required ProjectRepository projectRepository,
  });

  Future<List<ToolExecutionResult>> execute(
    Project project,
    List<CompletedToolCall> toolCalls,
  ) async {
    final results = <ToolExecutionResult>[];
    for (final tc in toolCalls) {
      try {
        final args = jsonDecode(tc.arguments) as Map<String, dynamic>;
        final result = await _executeSingle(project, tc.name, args);
        results.add(ToolExecutionResult(
          toolCallId: tc.id,
          toolName: tc.name,
          result: result,
          success: true,
        ));
      } catch (e) {
        results.add(ToolExecutionResult(
          toolCallId: tc.id,
          toolName: tc.name,
          result: '执行失败: $e',
          success: false,
        ));
      }
    }
    return results;
  }

  Future<String> _executeSingle(Project project, String name, Map<String, dynamic> args) async {
    switch (name) {
      case 'read_document':
        return _readDocument(project, args['filename'] as String);
      case 'web_search':
        return _searchService.searchAsText(args['query'] as String? ?? '');
      case 'create_document':
        return _createDocument(project, args);
      case 'update_document':
        return _updateDocument(project, args);
      case 'list_documents':
        return _listDocuments(project);
      case 'summarize_to_document':
        return _summarizeToDocument(project, args);
      default:
        return '未知工具: $name';
    }
  }

  // _readDocument / _createDocument / _updateDocument / _listDocuments / _summarizeToDocument
  // 逻辑同当前 ToolAgent，不再赘述
}
```

**ToolExecutionResult 增加 toolCallId**：

```dart
class ToolExecutionResult {
  final String toolCallId;  // 新增：用于构造 ChatMessage.tool(toolCallId:)
  final String toolName;
  final String result;
  final bool success;

  String toReportLine(int index) => '[$index] $toolName: $result';
}
```

---

### Step 4：改造 ChatStreamMixin

**文件**：lib/data/repositories/chat_repository/chat_stream.dart（修改）

改动要点：
1. LlmService → LlmClient
2. ToolAgent → ToolExecutor
3. chatStreamWithTools 改为流式多轮循环
4. buildContext 返回 openai_dart 的 ChatMessage 列表（替代 Map<String, String>）

**chatStream（无工具）改动**：

```dart
Stream<String> chatStream({...}) async* {
  if (_llmClient == null) throw Exception('API Key 未设置');

  final context = buildContext(...);
  final model = defaultModel?.isNotEmpty == true ? defaultModel! : project.model;

  await for (final event in _llmClient!.chatStream(
    messages: context,
    model: model,
    temperature: project.temperature,
    deepThinkingEnabled: deepThinkingEnabled,
  )) {
    if (event is TextTokenEvent) {
      if (event.isReasoning) {
        yield '<think>${event.token}</think>';
      } else {
        yield event.token;
      }
    }
    // ToolCallsEvent 不应出现在无工具模式下
  }
}
```

**chatStreamWithTools（核心改造）**：

```dart
Stream<String> chatStreamWithTools({...}) async* {
  if (_llmClient == null) throw Exception('API Key 未设置');

  final model = defaultModel?.isNotEmpty == true ? defaultModel! : project.model;
  var currentMessages = buildContext(...);

  final enabledTools = ToolDefinitions.getEnabledTools(
    project,
    searchEnabled: _searchService.hasApiKey,
  );

  const maxRounds = 5;

  for (var round = 0; round < maxRounds; round++) {
    var completedToolCalls = <CompletedToolCall>[];

    await for (final event in _llmClient!.chatStream(
      messages: currentMessages,
      model: model,
      tools: enabledTools,
      temperature: project.temperature,
      deepThinkingEnabled: deepThinkingEnabled,
    )) {
      switch (event) {
        case TextTokenEvent(:final token, :final isReasoning):
          if (isReasoning) {
            yield '<think>$token</think>';
          } else {
            yield token;
          }
        case ToolCallsEvent(:final toolCalls):
          completedToolCalls = toolCalls;
      }
    }

    if (completedToolCalls.isEmpty) break;

    // 执行工具
    final results = await _toolExecutor.execute(project, completedToolCalls);

    // 注入标准格式消息到上下文
    currentMessages.add(ChatMessage.assistant(
      content: null,
      toolCalls: completedToolCalls.map((tc) => ToolCall.functionCall(
        id: tc.id,
        call: FunctionCall(name: tc.name, arguments: tc.arguments),
      )).toList(),
    ));
    for (final r in results) {
      currentMessages.add(ChatMessage.tool(
        toolCallId: r.toolCallId,
        content: r.result,
      ));
    }

    // 继续循环，LLM 基于工具结果继续生成
  }
}
```

**buildContext 改动**：

返回类型从 `List<Map<String, String>>` 改为 `List<ChatMessage>`（openai_dart 的类型）。buildContextMessages 函数同步改造。

---

### Step 5：放开 default 项目工具限制

**文件**：lib/providers/chat_provider/chat_messages_mixin.dart（修改）

```dart
// 旧：default 项目不启用工具
final shouldUseTools = project != null && project.id != 'default';

// 新：所有项目都启用工具（web_search/存文档等基础能力不应受项目限制）
final shouldUseTools = project != null;
```

这配合 Step 3 中 ToolDefinitions 的改动，default 项目也能调用 web_search、create_document、summarize_to_document、list_documents。read_document 和 update_document 仍然需要有文档才启用（逻辑正确）。

---

### Step 6：改造 ChatSummaryMixin

**文件**：lib/data/repositories/chat_repository/chat_summary.dart（修改）

- LlmService → LlmClient
- chatSync 调用方式不变（LlmClient.chatSync 接口兼容）
- setLlmService → setLlmClient

---

### Step 7：改造 ChatRepository

**文件**：lib/data/repositories/chat_repository.dart（修改）

改动：
- 构造函数参数：ToolAgent toolAgent → ToolExecutor toolExecutor
- **统一 LlmClient 单例**：在 ChatRepository 层创建一个 LlmClient，传给 ChatStreamMixin 和 ChatSummaryMixin，避免各自创建导致双份 HTTP 连接
- setApiKey 中只更新这一个 LlmClient 实例

```dart
class ChatRepository {
  late final ChatCrudMixin _crudMixin;
  late final ChatStreamMixin _streamMixin;
  late final ChatSummaryMixin _summaryMixin;
  LlmClient? _llmClient;  // 统一单例

  ChatRepository({
    String apiKey = '',
    required ChatDao chatDao,
    required MessageDao messageDao,
    required ToolExecutor toolExecutor,
  }) {
    if (apiKey.isNotEmpty) {
      _llmClient = LlmClient(apiKey: apiKey);
    }
    _streamMixin = ChatStreamMixin(llmClient: _llmClient, toolExecutor: toolExecutor);
    _summaryMixin = ChatSummaryMixin(llmClient: _llmClient, ...);
  }

  void setApiKey(String apiKey) {
    _llmClient?.close();
    _llmClient = apiKey.isNotEmpty ? LlmClient(apiKey: apiKey) : null;
    _streamMixin.setLlmClient(_llmClient);
    _summaryMixin.setLlmClient(_llmClient);
  }
}
```

---

### Step 8：改造 DI 注册

**文件**：lib/injection.dart（修改）

```dart
// 旧
getIt.registerSingleton<ToolAgent>(ToolAgent(...));

// 新
getIt.registerSingleton<ToolExecutor>(ToolExecutor(
  searchService: SearchService(),
  documentService: getIt<DocumentService>(),
  projectRepository: getIt<ProjectRepository>(),
));

// ChatRepository 构造
getIt.registerSingleton<ChatRepository>(ChatRepository(
  chatDao: getIt<ChatDao>(),
  messageDao: getIt<MessageDao>(),
  toolExecutor: getIt<ToolExecutor>(),  // 改名
));
```

---

### Step 9：删除旧文件

**删除文件**：
- lib/services/llm_service.dart — 被 LlmClient 替代
- lib/data/models/tool_call.dart — 被 openai_dart 的 ToolCall / CompletedToolCall 替代
- lib/services/tool_agent.dart — 被 ToolDefinitions + ToolExecutor 替代

---

### Step 10：改造 buildContextMessages

**文件**：lib/domain/models/message.dart（修改）

buildContextMessages 返回类型从 `List<Map<String, String>>` 改为 `List<ChatMessage>`：

```dart
List<ChatMessage> buildContextMessages({
  required String systemPrompt,
  required List<ChatMessage> history,
  required String currentUserMessage,
  int maxHistoryLength = 20,
  String? chatSummary,
  String? projectSummary,
  List<String>? documents,
  bool searchEnabled = false,
  String? focusDocument,
}) {
  final messages = <ChatMessage>[];
  if (systemPrompt.isNotEmpty) {
    messages.add(ChatMessage.system(systemPrompt));
  }
  if (projectSummary != null && projectSummary.isNotEmpty) {
    messages.add(ChatMessage.system('【项目进展】$projectSummary'));
  }
  // ... 其余同逻辑，改为 ChatMessage.system / ChatMessage.user
  messages.add(ChatMessage.user(currentUserMessage));
  return messages;
}
```

注意：历史消息中的 ChatMessage 需要转换为 openai_dart 的 ChatMessage。需要新增 `ChatMessage.toOpenAiMessage()` 扩展方法，或者直接在 domain model 中增加转换方法。

---

### Step 11：补充测试

**新建文件**：
- test/services/llm_client_test.dart — LlmClient 流式/同步/tool_calls
- test/services/tool_executor_test.dart — ToolExecutor 各工具执行
- test/services/tool_definitions_test.dart — 工具定义生成

**修改文件**：
- test/repositories/chat_repository_test.dart — ToolAgent → ToolExecutor
- test/providers/chat_provider_test.dart — 适配新接口

---

## 四、文件改动清单

| 操作 | 文件 | 说明 |
|------|------|------|
| 新建 | lib/services/llm_client.dart | LlmClient 封装 openai_dart |
| 新建 | lib/services/tool_definitions.dart | 工具定义（从 ToolAgent 拆出） |
| 新建 | lib/services/tool_executor.dart | 工具执行器（ToolAgent 重命名+改造） |
| 新建 | test/services/llm_client_test.dart | LlmClient 测试 |
| 新建 | test/services/tool_executor_test.dart | ToolExecutor 测试 |
| 新建 | test/services/tool_definitions_test.dart | 工具定义测试 |
| 修改 | pubspec.yaml | 添加 openai_dart 依赖 |
| 修改 | lib/data/repositories/chat_repository/chat_stream.dart | 流式多轮循环 + LlmClient + ToolExecutor |
| 修改 | lib/providers/chat_provider/chat_messages_mixin.dart | 放开 default 项目工具限制 |
| 修改 | lib/data/repositories/chat_repository/chat_summary.dart | LlmService → LlmClient |
| 修改 | lib/data/repositories/chat_repository.dart | ToolAgent → ToolExecutor |
| 修改 | lib/domain/models/message.dart | buildContextMessages 返回 ChatMessage |
| 修改 | lib/injection.dart | DI 注册更新 |
| 修改 | test/repositories/chat_repository_test.dart | 适配新接口 |
| 修改 | test/providers/chat_provider_test.dart | 适配新接口 |
| 删除 | lib/services/llm_service.dart | 被 LlmClient 替代 |
| 删除 | lib/data/models/tool_call.dart | 被 openai_dart 类型替代 |
| 删除 | lib/services/tool_agent.dart | 被 ToolDefinitions + ToolExecutor 替代 |

---

## 五、Tool Call UI 展示设计

### 5.1 当前问题

tool 调用对用户完全透明——只有同步等待的黑箱期，用户不知道正在读文档/搜索/修改。

### 5.2 目标效果

```
🤔 正在思考...                          ← thinking，ReasoningPanel 折叠
🔍 正在搜索"最新AI新闻"...               ← tool call 开始，独立状态行
   └ 搜索完成，获取3个结果 (1.2s)         ← tool call 结束，可展开看结果
📄 正在读取"角色设定.md"...               ← 另一个tool call
   └ 读取完成，1200字 (0.3s)
✍️ 正在修改"角色设定.md"...
   └ 修改完成 +5行 -2行 (0.8s)

已经帮你修改了角色设定，将年龄...         ← 最终自然语言回复
```

### 5.3 数据模型

**新建文件**：lib/domain/models/tool_call_status.dart

```dart
enum ToolCallPhase { running, done, error }

class ToolCallStatus {
  final String toolCallId;      // 对应 CompletedToolCall.id
  final String toolName;        // 'web_search' / 'read_document' / ...
  final String displayName;     // '搜索' / '读取' / '修改' / '创建'
  final ToolCallPhase phase;
  final String? summary;        // '搜索完成，获取3个结果 (1.2s)'
  final String? detail;         // 完整结果（可展开查看）
  final DateTime startTime;
  final Duration? elapsed;      // 执行耗时

  // 名称映射
  static const _displayNames = {
    'web_search': '搜索',
    'read_document': '读取',
    'create_document': '创建',
    'update_document': '修改',
    'list_documents': '列出文档',
    'summarize_to_document': '整理',
  };
}
```

### 5.4 Provider 层改造

**修改文件**：lib/providers/chat_provider/chat_streaming_mixin.dart

新增流式 tool call 状态管理：

```dart
// ChatStreamingMixin 新增字段
List<ToolCallStatus> _toolCallStatuses = [];
List<ToolCallStatus> get toolCallStatuses => _toolCallStatuses;

// 工具开始执行时调用
void onToolCallsStarted(List<CompletedToolCall> toolCalls) {
  _toolCallStatuses = toolCalls.map((tc) => ToolCallStatus(
    toolCallId: tc.id,
    toolName: tc.name,
    displayName: ToolCallStatus._displayNames[tc.name] ?? tc.name,
    phase: ToolCallPhase.running,
    startTime: DateTime.now(),
  )).toList();
  notify();
}

// 单个工具执行完成时调用
void onToolCallCompleted(String toolCallId, String summary, {String? detail}) {
  _toolCallStatuses = _toolCallStatuses.map((s) =>
    s.toolCallId == toolCallId
      ? s.copyWith(
          phase: ToolCallPhase.done,
          summary: summary,
          detail: detail,
          elapsed: DateTime.now().difference(s.startTime),
        )
      : s
  ).toList();
  notify();
}
```

### 5.5 Stream 传递机制

当前 `Stream<String>` 只传文本 token。需要扩展为传递 tool call 状态。

**方案**：改造 `chatStreamWithTools` 的返回类型，从 `Stream<String>` 改为 `Stream<ChatStreamEvent>`：

```dart
/// 聊天流事件（Provider 层消费）
sealed class ChatStreamEvent {}

/// 文本 token
class ChatTextEvent extends ChatStreamEvent {
  final String token;
  final bool isReasoning;
  ChatTextEvent(this.token, {this.isReasoning = false});
}

/// 工具调用开始
class ChatToolCallsStartedEvent extends ChatStreamEvent {
  final List<CompletedToolCall> toolCalls;
  ChatToolCallsStartedEvent(this.toolCalls);
}

/// 单个工具调用完成
class ChatToolCallCompletedEvent extends ChatStreamEvent {
  final String toolCallId;
  final String summary;    // "搜索完成，获取3个结果"
  final String? detail;    // 完整结果文本
  ChatToolCallCompletedEvent(this.toolCallId, this.summary, {this.detail});
}
```

**ChatStreamMixin.chatStreamWithTools 改造**：

```dart
Stream<ChatStreamEvent> chatStreamWithTools({...}) async* {
  // ... 多轮循环
  for (var round = 0; round < maxRounds; round++) {
    // 流式输出 thinking + content
    await for (final event in _llmClient!.chatStream(...)) {
      switch (event) {
        case TextTokenEvent(:final token, :final isReasoning):
          yield ChatTextEvent(token, isReasoning: isReasoning);
        case ToolCallsEvent(:final toolCalls):
          completedToolCalls = toolCalls;
      }
    }
    if (completedToolCalls.isEmpty) break;

    // 通知 UI：工具开始执行
    yield ChatToolCallsStartedEvent(completedToolCalls);

    // 执行工具
    final results = await _toolExecutor.execute(project, completedToolCalls);
    for (final r in results) {
      // 通知 UI：单个工具完成
      yield ChatToolCallCompletedEvent(r.toolCallId, r.toSummary(), detail: r.result);
    }

    // 注入上下文，继续循环
    // ...
  }
}
```

### 5.6 Provider 消费 ChatStreamEvent

**修改文件**：lib/providers/chat_provider/chat_messages_mixin.dart

```dart
// sendMessage 中的 stream.listen 改造
subscription = repository.chatStreamWithTools(...).listen((event) {
  switch (event) {
    case ChatTextEvent(:final token, :final isReasoning):
      processToken(token, isReasoning: isReasoning);  // 原有逻辑
    case ChatToolCallsStartedEvent(:final toolCalls):
      onToolCallsStarted(toolCalls);  // 新增：更新状态
    case ChatToolCallCompletedEvent(:final toolCallId, :final summary, :final detail):
      onToolCallCompleted(toolCallId, summary, detail: detail);  // 新增
  }
});
```

### 5.7 UI 组件

**新建文件**：lib/widgets/tool_call_panel.dart

```dart
class ToolCallPanel extends StatelessWidget {
  final List<ToolCallStatus> statuses;

  // 渲染逻辑：
  // 每个status一行：
  //   running: 图标(旋转) + "正在{displayName}..." + 参数摘要
  //   done:    图标(勾) + summary + 展开箭头
  //   error:   图标(叉) + 错误信息
  //
  // 样式：浅色背景卡片，左侧竖线颜色按phase区分
  //   running: 蓝色
  //   done:    绿色
  //   error:   红色
}
```

**修改文件**：lib/screens/chat/chat_message_list.dart

在流式消息的 `buildMessageContent` 中，`ReasoningPanel` 和正文之间插入 `ToolCallPanel`：

```dart
// 流式消息渲染
Widget buildMessageContent({...}) {
  return Column(
    children: [
      if (reasoningText != null) ReasoningPanel(...),
      if (provider.toolCallStatuses.isNotEmpty)          // 新增
        ToolCallPanel(statuses: provider.toolCallStatuses), // 新增
      MarkdownBody(data: displayText),                    // 正文
    ],
  );
}
```

### 5.8 ToolExecutionResult.toSummary()

```dart
String toSummary() {
  if (!success) return '执行失败';
  final elapsed = ...;  // 计算耗时
  switch (toolName) {
    case 'web_search':
      return '搜索完成$elapsed';  // 结果数量在result中解析
    case 'read_document':
      return '读取完成${_charCount(result)}字$elapsed';
    case 'create_document':
      return '创建完成$elapsed';
    case 'update_document':
      return '修改完成$elapsed';  // diff摘要
    case 'list_documents':
      return '列出${_docCount(result)}个文档$elapsed';
    case 'summarize_to_document':
      return '整理完成$elapsed';
    default:
      return '完成$elapsed';
  }
}
```

### 5.9 文件改动追加

| 操作 | 文件 | 说明 |
|------|------|------|
| 新建 | lib/domain/models/tool_call_status.dart | 工具调用状态模型 |
| 新建 | lib/widgets/tool_call_panel.dart | 工具调用状态面板组件 |
| 修改 | lib/providers/chat_provider/chat_streaming_mixin.dart | 新增 toolCallStatuses 状态管理 |
| 修改 | lib/providers/chat_provider/chat_messages_mixin.dart | 消费 ChatStreamEvent |
| 修改 | lib/screens/chat/chat_message_list.dart | 插入 ToolCallPanel |

## 六、风险与缓解

| 风险 | 缓解措施 |
|------|---------|
| openai_dart 的 reasoningDelta 不可直接获取 | 从 accumulator.reasoningContent 差量获取（记录上次长度） |
| DeepSeek 流式 tool_calls 格式与 OpenAI 有细微差异 | ChatStreamAccumulator 已标注支持 DeepSeek，实测验证 |
| buildContextMessages 返回类型变更影响面大 | Step 10 单独改，先确保编译通过再跑测试 |
| 多轮循环可能导致无限调用 | maxRounds = 5 硬上限 |
| ChatMessage 类型冲突（domain model vs openai_dart） | import alias: `import 'package:openai_dart/openai_dart.dart' as oai;` |
| tool call 消息不持久化 | **TODO**: 当前与旧代码行为一致（probe也不持久化）。后续可扩展 ChatMessage 表增加 toolCalls 字段，或在 history 尾部追加一条 assistant 消息包含工具摘要 |
| Stream<String> → Stream<ChatStreamEvent> 影响面 | chatStream（无工具）保持返回 Stream<String>；chatStreamWithTools 返回 Stream<ChatStreamEvent>。Provider 层 listen 分别处理 |

---

## 七、验证

```bash
flutter pub get
dart format .
flutter analyze
flutter test
# 手动验证：
# 1. 发送普通消息 → 流式输出正常（thinking + content）
# 2. 发送"修改角色设定" → LLM 调用 read_document → 再调 update_document → 流式回复
# 3. 发送"搜索最新AI新闻" → LLM 调用 web_search → 流式回复
# 4. 深度思考 + 工具调用 → thinking 实时显示 → 工具执行 → 回复
# 5. 无主题(default)聊天 → 发送"搜索XXX" → web_search 正常调用 ← D8 验证
# 6. 无主题(default)聊天 → 发送"存下来" → create_document 正常调用 ← D8 验证
# 7. Tool Call UI：发送"搜索XXX" → 看到"正在搜索..." → 搜索完显示摘要 ← 5.2 验证
# 8. Tool Call UI：多轮循环 → read → update → 每步都有状态显示 ← 5.2 验证
```
