# VoiceChat UI 改造与提示词润色计划

## 1. 修复新建 Project 弹窗不消失 (P0)
- **文件**: `lib/utils/dialogs.dart`
- **修改点**: 在 `showCreateProjectDialog` 的 `FilledButton` 回调中，调用 `context.go('/chat')` 前增加 `Navigator.pop(context)`。
- **目的**: 确保创建成功后关闭对话框并跳转。

## 2. 全局文案中文化 (P1)
- **涉及文件**: 
  - `lib/widgets/app_drawer.dart`: 将 "Projects" 改为 "主题"，"暂无 Project" 改为 "暂无主题"，"查看更多 Projects" 改为 "查看全部主题"。
  - `lib/screens/project_list_screen.dart`: 将 AppBar 标题和空状态文案中的 "Project" 替换为 "主题"。
  - `lib/screens/project_detail_screen.dart`: 将 AppBar 标题 "Project 设置" 改为 "主题设置"。
  - `lib/utils/dialogs.dart`: 将 "创建 Project" 改为 "创建主题"。

## 3. 优化 Project 首页布局 (P1)
- **文件拆分原则**: 遵循单一职责，将 `project_home_view.dart` 中的逻辑拆分为多个小组件。
- **新建组件**:
  - `lib/widgets/project/project_header.dart`: 包含项目名称、提示词及编辑图标。
  - `lib/widgets/project/document_list_section.dart`: 包含文档列表、上传和新建按钮。
  - `lib/widgets/project/chat_history_section.dart`: 包含对话记录列表。
- **主视图更新**: `lib/widgets/project_home_view.dart` 仅作为容器，组合上述子组件。

## 4. 实现文档管理基础功能 (P1)
- **新建工具类**: `lib/utils/document_path_resolver.dart`
  - 实现 `copyFileToProject`：将选中的文件复制到 `{appData}/projects/{id}/documents/` 目录。
  - 实现路径解析和删除逻辑。
- **集成上传**: 
  - 修改 `lib/providers/project_provider.dart` 的 `addDocument`，在存入数据库前先调用 `DocumentPathResolver` 复制文件。
  - 在 `document_list_section.dart` 中实现 `_uploadDocument`，使用 `file_picker` 选择文件并调用 Provider。

## 5. 增加提示词 AI 润色功能 (P2)
- **服务层扩展**: `lib/services/prompt_polish_service.dart` (新建)
  - 封装 LLM 调用逻辑，提供 `polish(String prompt)` 方法，要求 AI 优化用户输入的提示词。
- **UI 交互更新**: `lib/widgets/project/edit_prompt_dialog.dart` (新建)
  - 从 `project_home_view.dart` 中提取 `_showEditPromptDialog` 逻辑。
  - 在对话框底部增加“AI 润色”按钮。
  - 点击后显示加载状态，调用 `PromptPolishService` 并将结果回填到输入框中。

## 6. 验证与收尾
- 运行应用检查弹窗是否正常关闭。
- 确认所有界面不再出现英文 "Project"。
- 测试文档上传后是否在本地文件系统生成对应文件。
- 测试提示词润色功能是否能正确返回优化后的文本。