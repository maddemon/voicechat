# VoiceChat App UI 改造计划

## 问题列表

| # | 问题描述 | 优先级 | 涉及文件 |
|---|----------|--------|----------|
| 1 | 新建 Project 后弹窗没有消失 | P0 | lib/utils/dialogs.dart |
| 2 | Project 首页提示词重复展示，顶部提示词末尾需加编辑图标 | P1 | lib/widgets/project_home_view.dart |
| 3 | 目前还不能上传文档，该功能还未实现 | P1 | lib/screens/project_detail_screen.dart, lib/widgets/project_home_view.dart |
| 4 | 移除设置，变成文档列表，右侧可增加上传和创建两个选项 | P2 | lib/widgets/project_home_view.dart |
| 5 | 创建文档时，可以通过对话进行文档的编写和修改 | P2 | lib/providers/chat_provider.dart, lib/services/document_service.dart (新增) |
| 6 | Project 首页移除新对话大按钮，右上角已有创建对话入口 | P1 | lib/widgets/project_home_view.dart |
| 7 | 查看所有 Projects 入口文案改为中文 | P1 | lib/widgets/app_drawer.dart |
| 8 | Project 全面展示中文，如"主题" | P1 | 全局替换 |

---

## 架构补充说明

### 文档存储机制

**当前状态分析**:
- `Project` 模型的 `documents` 字段是 `List<String>`，存储的是文件路径
- `ProjectRepository.addDocument` 只是将路径追加到列表，没有文件复制操作
- `file_picker` 依赖已添加（版本 ^8.0.0）

**存储设计**:
```
应用目录结构:
{appData}/
  projects/
    {project_id}/
      documents/
        doc_1716000000000_example.md   # 时间戳_原始文件名
        doc_1716000000001_another.txt
```

**路径存储规范**:
- 数据库中存储**相对路径**（相对于应用数据目录）
- 例如: `projects/{project_id}/documents/{filename}`
- 这样迁移或备份时路径不受影响

**工具类职责** (新建 `lib/utils/document_path_resolver.dart`):
```dart
class DocumentPathResolver {
  // 获取项目文档目录
  Future<Directory> getProjectDocumentsDir(String projectId);

  // 上传时复制文件到规范目录，返回相对路径
  Future<String> copyFileToProject(String projectId, String sourcePath);

  // 获取文档完整路径（用于读取）
  Future<String> getDocumentFullPath(String relativePath);

  // 删除文档文件
  Future<void> deleteDocumentFile(String relativePath);
}
```

---

## 详细实施步骤

### 1. 新建 Project 后弹窗不消失 (P0)

**文件**: `lib/utils/dialogs.dart`

**问题位置**: 第 44-55 行

**修复**: 在 `context.go('/chat')` 之前添加 `Navigator.pop(context)`

```dart
onPressed: () async {
  if (nameController.text.trim().isNotEmpty) {
    await context.read<ProjectProvider>().createProject(...);
    if (context.mounted) {
      Navigator.pop(context);  // 关闭对话框
      context.go('/chat');
    }
  }
},
```

---

### 2. Project 首页提示词末尾加编辑图标 (P1)

**文件**: `lib/widgets/project_home_view.dart`

**问题位置**: 第 50-60 行

**修改**: 将提示词部分改为可点击 Row，在末尾添加编辑图标

```dart
Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Expanded(
      child: Text(
        project.systemPrompt.isNotEmpty
            ? '提示词: ${project.systemPrompt}'
            : '暂无自定义提示词',
        style: TextStyle(
          color: theme.colorScheme.outline,
          fontSize: 13,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    ),
    InkWell(
      onTap: () => _showEditPromptDialog(context, project),
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Icon(Icons.edit, size: 16, color: theme.colorScheme.primary),
      ),
    ),
  ],
)
```

---

### 3. 上传文档完整流程 (P1)

#### 3.1 新建工具类

**新建文件**: `lib/utils/document_path_resolver.dart`

**职责**:
- 管理文档存储路径
- 处理文件上传、删除操作
- 提供路径解析

```dart
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class DocumentPathResolver {
  static const String _projectsDir = 'projects';
  static const String _documentsDir = 'documents';

  Future<String> getAppDataDir() async {
    final dir = await getApplicationDocumentsDirectory();
    return dir.path;
  }

  Future<Directory> getProjectDocumentsDir(String projectId) async {
    final appDataDir = await getAppDataDir();
    final projectDir = Directory('$appDataDir/$_projectsDir/$projectId/$_documentsDir');
    if (!await projectDir.exists()) {
      await projectDir.create(recursive: true);
    }
    return projectDir;
  }

  Future<String> copyFileToProject(String projectId, String sourcePath) async {
    final docDir = await getProjectDocumentsDir(projectId);
    final sourceFile = File(sourcePath);
    final originalName = sourceFile.uri.pathSegments.last;
    final safeName = _sanitizeFileName(originalName);
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final fileName = 'doc_${timestamp}_$safeName';

    final destFile = File('${docDir.path}/$fileName');
    await sourceFile.copy(destFile.path);

    return '$_projectsDir/$projectId/$_documentsDir/$fileName';
  }

  Future<String> getDocumentFullPath(String relativePath) async {
    final appDataDir = await getAppDataDir();
    return '$appDataDir/$relativePath';
  }

  Future<void> deleteDocumentFile(String relativePath) async {
    final fullPath = await getDocumentFullPath(relativePath);
    final file = File(fullPath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  String _sanitizeFileName(String name) {
    return name.replaceAll(RegExp(r'[^\w\s.-]'), '_');
  }
}
```

#### 3.2 修改上传逻辑

**文件**: `lib/providers/project_provider.dart`

在 `addDocument` 方法中集成 `DocumentPathResolver`:

```dart
Future<void> addDocument(String projectId, String sourcePath) async {
  final relativePath = await _pathResolver.copyFileToProject(projectId, sourcePath);
  await _repository.addDocument(projectId, relativePath);
  // ... 更新状态
}
```

#### 3.3 Project 首页上传入口

**文件**: `lib/widgets/project_home_view.dart`

在"设置"区块改为文档列表，右侧添加上传按钮:

```dart
// 文档列表区域
Row(
  mainAxisAlignment: MainAxisAlignment.spaceBetween,
  children: [
    Text('文档', style: theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.bold,
    )),
    Row(
      children: [
        IconButton(
          icon: const Icon(Icons.upload_file),
          tooltip: '上传文档',
          onPressed: () => _uploadDocument(context, project),
        ),
        IconButton(
          icon: const Icon(Icons.add),
          tooltip: '新建文档',
          onPressed: () => _showCreateDocumentDialog(context, project),
        ),
      ],
    ),
  ],
),
if (currentProject.documents.isEmpty)
  Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Center(
      child: Text('暂无文档', style: TextStyle(color: theme.colorScheme.outline)),
    ),
  )
else
  ...currentProject.documents.map((doc) => _DocumentListItem(
        relativePath: doc,
        onDelete: () => _removeDocument(context, project, doc),
        onView: () => _viewDocument(context, doc),
      )),
```

---

### 4. 移除设置区块，改成文档列表 (P2)

**文件**: `lib/widgets/project_home_view.dart`

**问题位置**: 第 105-142 行

**需要删除**:
- 第 107-126 行: "设置"标题和"全局提示词" Card（已在顶部添加编辑图标，这里冗余）
- 第 127-141 行: "文档" Card（需要改成内联列表，不再用弹窗）

**需要保留**:
- `_showEditPromptDialog` 方法（顶部编辑图标会调用）
- 文档相关方法（改成内联操作）

---

### 5. 文档创建与修改交互 (P2)

#### 5.1 创建文档流程

**交互设计**:

```
用户点击"新建文档"按钮
  ↓
弹出对话框，输入文档名称（必填）和初始内容（可选）
  ↓
创建空文档或带初始内容的文档
  ↓
返回文档列表，高亮显示新文档
```

**实现**:

```dart
void _showCreateDocumentDialog(BuildContext context, Project project) {
  final nameController = TextEditingController();
  final contentController = TextEditingController();

  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('新建文档'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameController,
            decoration: const InputDecoration(
              labelText: '文档名称',
              hintText: '例如：学习计划',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: contentController,
            decoration: const InputDecoration(
              labelText: '初始内容（可选）',
              hintText: '可以直接输入内容，也可以通过对话生成',
              border: OutlineInputBorder(),
            ),
            maxLines: 5,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () async {
            final name = nameController.text.trim();
            if (name.isEmpty) return;

            // 创建文档文件
            await _createDocument(
              context,
              project,
              name,
              contentController.text.trim(),
            );
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('创建'),
        ),
      ],
    ),
  );
}
```

#### 5.2 通过对话修改文档

**核心设计**:
- 不采用左右布局，保持简单
- 在聊天框上方显示文档状态栏
- AI 回复中使用 diff 格式展示修改
- 用户确认后应用修改

**聊天框上方文档状态栏**:

在 `ChatScreen` 的 body 中，消息列表上方添加:

```dart
// 在 ChatScreen.build() 中，Expanded(消息列表) 上方
if (projectProvider.currentProject?.documents.isNotEmpty ?? false)
  Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    decoration: BoxDecoration(
      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
      border: Border(
        bottom: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
    ),
    child: Row(
      children: [
        Icon(Icons.description, size: 16, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${projectProvider.currentProject!.documents.length} 个文档',
            style: TextStyle(
              color: theme.colorScheme.primary,
              fontSize: 13,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        TextButton(
          onPressed: () => _showDocumentsDialog(context),
          child: const Text('查看'),
        ),
      ],
    ),
  ),
```

#### 5.3 文档查看弹窗

**实现**: 使用 `showModalBottomSheet` 展示文档列表，点击后打开详情页面

```dart
void _showDocumentsDialog(BuildContext context, Project project) {
  showModalBottomSheet(
    context: context,
    builder: (ctx) => ListView.builder(
      itemCount: project.documents.length,
      itemBuilder: (context, index) {
        final doc = project.documents[index];
        final name = doc.split(Platform.pathSeparator).last;
        return ListTile(
          leading: const Icon(Icons.description),
          title: Text(name),
          onTap: () {
            Navigator.pop(ctx);
            _viewDocumentContent(context, doc);
          },
        );
      },
    ),
  );
}

void _viewDocumentContent(BuildContext context, String docPath) async {
  final fullPath = await _pathResolver.getDocumentFullPath(docPath);
  final file = File(fullPath);
  final content = await file.readAsString();

  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(docPath.split(Platform.pathSeparator).last),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: SelectableText(content),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
}
```

#### 5.4 AI 修改文档的 System Prompt

**位置**: `lib/providers/chat_provider.dart` 或 `lib/services/document_service.dart`

**当用户选择某个文档进行修改时，附加的 System Prompt**:

```
你正在帮助用户修改文档《{文档名称}》。

当用户要求修改文档内容时，请严格按照以下格式回复：

1. 先用简短的中文说明要做什么修改
2. 使用 Markdown 代码块展示修改，格式如下：

```diff
--- {文档名称}
+++ {文档名称}

(使用统一 diff 格式展示变化，以 + 开头的行表示新增，以 - 开头的行表示删除)
```

3. 最后询问用户是否确认应用修改

注意事项：
- 保持文档的 Markdown 格式
- 只展示需要修改的部分，不要输出完整文档
- diff 格式必须正确，否则无法应用修改
```

#### 5.5 Diff 解析和应用机制

**新建文件**: `lib/utils/diff_parser.dart`

```dart
class DiffParser {
  static List<DiffChange> parse(String diffContent) {
    final changes = <DiffChange>[];
    final lines = diffContent.split('\n');

    for (final line in lines) {
      if (line.startsWith('+') && !line.startsWith('+++')) {
        changes.add(DiffChange(
          type: DiffType.add,
          content: line.substring(1),
        ));
      } else if (line.startsWith('-') && !line.startsWith('---')) {
        changes.add(DiffChange(
          type: DiffType.remove,
          content: line.substring(1),
        ));
      } else if (!line.startsWith('@@') && !line.startsWith('diff') &&
                 !line.startsWith('---') && !line.startsWith('+++')) {
        changes.add(DiffChange(
          type: DiffType.context,
          content: line,
        ));
      }
    }

    return changes;
  }

  static String applyChanges(String originalContent, List<DiffChange> changes) {
    final originalLines = originalContent.split('\n');
    final result = <String>[];
    int contextIndex = 0;

    for (final change in changes) {
      switch (change.type) {
        case DiffType.add:
          result.add(change.content);
          break;
        case DiffType.remove:
          if (contextIndex < originalLines.length) {
            contextIndex++;
          }
          break;
        case DiffType.context:
          if (contextIndex < originalLines.length) {
            result.add(originalLines[contextIndex]);
            contextIndex++;
          }
          break;
      }
    }

    return result.join('\n');
  }

  static String extractDiffFromMessage(String aiMessage) {
    final diffRegex = RegExp(r'```diff\s*\n([\s\S]*?)\n```');
    final match = diffRegex.firstMatch(aiMessage);
    return match?.group(1) ?? '';
  }
}

enum DiffType { add, remove, context }

class DiffChange {
  final DiffType type;
  final String content;

  DiffChange({required this.type, required this.content});
}
```

**应用修改交互**:

在聊天 UI 中，当 AI 回复包含 diff 时，在消息下方显示操作按钮:

```dart
// 在 ChatScreen 的消息渲染中，检测 diff 格式
Widget _buildMessageWithDiffActions(TextMessage message) {
  final diffContent = DiffParser.extractDiffFromMessage(message.text);
  final hasDiff = diffContent.isNotEmpty;

  return Column(
    children: [
      // 原有消息渲染
      ChatBubble(message: message),

      if (hasDiff)
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            OutlinedButton(
              onPressed: () => _previewDiff(context, diffContent),
              child: const Text('预览修改'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => _applyDiff(context, diffContent),
              child: const Text('应用修改'),
            ),
          ],
        ),
    ],
  );
}
```

---

### 6. 移除 Project 首页的新对话大按钮 (P1)

**文件**: `lib/widgets/project_home_view.dart`

**问题位置**: 第 63-68 行

**修改**: 删除 `_ActionCard` 组件，直接显示"对话记录"标题

```dart
// 删除这部分:
_ActionCard(
  icon: Icons.chat_bubble_outline,
  title: '新对话',
  subtitle: '在此主题下开始新对话',
  onTap: onNewChat,
),

const SizedBox(height: 24),

// 修改后直接:
Text('对话记录', style: theme.textTheme.titleMedium?.copyWith(
  fontWeight: FontWeight.bold,
)),
```

**注意**: `onNewChat` 回调和参数保留，供其他地方使用。

---

### 7. 侧边栏文案改为中文 (P1)

**文件**: `lib/widgets/app_drawer.dart`

| 行号 | 原文案 | 新文案 |
|------|--------|--------|
| 74 | `'Projects'` | `'主题'` |
| 99 | `'暂无 Project'` | `'暂无主题'` |
| 137 | `'查看更多 Projects'` | `'查看全部主题'` |

---

### 8. Project 全面展示中文 (P1)

**全局替换**: 所有显示 "Project" 的文案改为 "主题"

| 文件 | 行号 | 原文案 | 新文案 |
|------|------|--------|--------|
| lib/screens/project_list_screen.dart | 29 | `'Projects'` | `'主题'` |
| lib/screens/project_list_screen.dart | 49 | `'暂无 Project'` | `'暂无主题'` |
| lib/screens/project_list_screen.dart | 58 | `'点击右下角 + 创建第一个 Project'` | `'点击右下角 + 创建第一个主题'` |
| lib/screens/project_detail_screen.dart | 89 | `'Project 设置'` | `'主题设置'` |
| lib/utils/dialogs.dart | 14 | `'创建 Project'` | `'创建主题'` |
| lib/widgets/app_drawer.dart | 多处 | `Project` | `主题` |

---

## 实施顺序

| 步骤 | 任务 | 优先级 | 依赖 |
|------|------|--------|------|
| 1 | 修复弹窗不消失 (1) | P0 | 无 |
| 2 | 文案中文化 (7, 8) | P1 | 无 |
| 3 | 移除 Project 首页新对话大按钮 (6) | P1 | 无 |
| 4 | 顶部提示词加编辑图标 (2) | P1 | 无 |
| 5 | 新建 DocumentPathResolver 工具类 (3) | P1 | 无 |
| 6 | 确认上传文档功能 (3) | P1 | 步骤 5 |
| 7 | 移除设置改成文档列表 (4) | P2 | 步骤 5, 6 |
| 8 | 实现文档创建功能 (5) | P2 | 步骤 5, 7 |
| 9 | 实现文档查看弹窗 (5) | P2 | 步骤 5, 7 |
| 10 | 实现 Diff 解析和应用 (5) | P2 | 步骤 9 |

---

## 新增文件清单

| 文件路径 | 用途 |
|----------|------|
| `lib/utils/document_path_resolver.dart` | 文档路径管理工具类 |
| `lib/utils/diff_parser.dart` | Diff 格式解析和应用 |

---

## 修改文件清单

| 文件路径 | 修改内容 |
|----------|----------|
| `lib/utils/dialogs.dart` | 修复弹窗不消失，文案中文化 |
| `lib/widgets/project_home_view.dart` | 移除新对话按钮、提示词加编辑图标、文档列表改造 |
| `lib/widgets/app_drawer.dart` | 文案中文化 |
| `lib/screens/project_list_screen.dart` | 文案中文化 |
| `lib/screens/project_detail_screen.dart` | 文案中文化 |
| `lib/providers/project_provider.dart` | 集成 DocumentPathResolver |

---

## 验证清单

- [ ] 新建主题后对话框正确关闭
- [ ] 主题首页顶部提示词可点击编辑
- [ ] 主题首页不再显示新对话大按钮
- [ ] 上传文档功能正常工作，文件保存到正确目录
- [ ] 文档列表显示正常，包含上传/创建按钮
- [ ] 文档按钮在聊天框上方，点击可查看文档内容
- [ ] 新建文档对话框正常，创建成功
- [ ] AI 修改文档时显示 diff 格式
- [ ] 用户可预览和应用 diff 修改
- [ ] 侧边栏文案显示中文"主题"
- [ ] 所有界面无英文 "Project" 字样
- [ ] 文档路径使用相对路径，不受应用安装路径影响
- [ ] 删除文档时同时删除文件系统中的文件

---

## 风险点和注意事项

### 1. 文档内容读取性能
- 如果文档很大（>1MB），直接读取可能阻塞主线程
- 后续可考虑使用 `compute` 隔离读取，或分页加载

### 2. Diff 解析可靠性
- AI 生成的 diff 格式可能不规范
- 需要严格的错误处理和用户反馈
- 建议提供"手动编辑"备选方案

### 3. 文件并发安全
- 多用户同时编辑同一文档可能导致冲突
- 当前是单用户本地应用，风险较低
- 可考虑添加简单的文件锁机制

### 4. 存储配额
- 大量文档可能占用较多存储空间
- 建议在设置中添加存储管理页面
- MVP 阶段暂不考虑，V2 优化
