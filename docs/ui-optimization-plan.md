# 界面优化与功能调整实施计划（修正版）

## 概述
本计划针对 8 个需求模块 + 代码拆分，按 **改动范围从小到大** 排序。

---

## Phase 1: 侧边栏头部视觉优化

### 涉及文件
- `lib/widgets/app_drawer.dart`

### 改动内容
1. **头部重新设计**：移除 `DrawerHeader`，替换为紧凑的一行布局：
   - `ListTile(leading: CircleAvatar(...), title: Text("心旅"))` 或自定义 `Row`
   - 图标 + "心旅" 文字在一行内
2. **移除 API Key 状态文字**：删除 `Consumer<SettingsProvider>` 中显示 "API Key 已配置 / 请配置 API Key" 的部分
3. **保留所有列表项**：聊天记录、Projects 列表、设置按钮保持不动
4. **不缩小侧边栏宽度**

---

## Phase 2: chat_screen.dart 代码拆分

### 涉及文件
- `lib/screens/chat_screen.dart` → 拆分为多个文件

### 拆分方案
将 `chat_screen.dart` 中的以下组件抽取到独立文件：

|文件：

| 组件 | 目标文件 | 说明 |
|------|----------|------|
| `_VoiceComposer` + `_VoiceComposerState` | `lib/widgets/voice_composer.dart` | 录音/键盘输入组件 |
| `_ActionCard` | `lib/widgets/action_card.dart` | 欢迎页动作卡片 |
| `_RecentChatList` + `_RecentChatListState` | `lib/widgets/recent_chat_list.dart` | 最近聊天列表 |
| `_buildWelcomeView()` 方法体 | `lib/widgets/welcome_view.dart` | 欢迎页整体 widget |
| `ComposerHeightNotifier` | `lib/widgets/voice_composer.dart` | 输入框高度通知器 |

拆分后 `chat_screen.dart` 只保留：
- `ChatScreen` + `_ChatScreenState`
- 导入语句
- `_sendMessage`, `_handleVoiceSend`, `_loadCurrentMessages`, `_initStreamListener` 等方法

---

## Phase 3: 语速配置参数调整

### 涉及文件
- `lib/screens/settings_screen.dart`（第 429-430 行）

### 改动内容
1. **修改 Slider 范围**：`min: 0.25, max: 0.75` → `min: 0.5, max: 2.0`
2. **调整 divisions**：`divisions: 10` → `divisions: 15`（步进 0.1）

---

## Phase 4: 功能状态提示统一

### 涉及文件
- `lib/screens/settings_screen.dart`

### 改动内容
在 `_buildDeepseekCard()` 和 `_buildXunfeiCard()` 标题行右侧，添加状态指示器：
- **大模型**：Key 非空→"已就绪"（绿色），空→"待配置"（灰色）
- **讯飞语音**：三项凭证全非空→"已就绪"（绿色），任一空→"待配置"（灰色）
- 完全复用 `_buildSearchCard` 中的状态标签样式

---

## Phase 5: 设置界面交互改进（实时自动保存）

### 涉及文件
- `lib/screens/settings_screen.dart`

### 改动内容
1. **移除保存按钮**：删除底部的 `FilledButton.icon`
2. **移除 `_isSaving` 状态和 `_saveAll()` 方法**
3. **各输入框添加实时保存**：`onChanged` + debounce（500ms）调用 `settingsProvider.updateSettings`
4. **已有自动保存**：模型下拉框保持；语速 Slider、搜索引擎下拉框、搜索 API Key 补充 `updateSettings` 调用
5. **保存反馈**：`SnackBar` 短暂提示

---

## Phase 6: 首页交互元素位置修正

### 涉及文件
- `lib/screens/chat_screen.dart`（拆分后）
- `lib/widgets/voice_composer.dart`

### 改动内容
1. 确保 `Chat` widget 的 `composerBuilder` 输出的 composer 固定在屏幕底部
2. `EmptyChatListBuilder`（拆分后的 `WelcomeView`）不会撑满 Expanded 遮挡 composer
3. 验证 welcome 视图内容可滚动且不盖住底部输入框

---

## Phase 7: 聊天输入框交互与视觉优化 + 键盘输入功能修复

### 涉及文件
- `lib/widgets/voice_composer.dart`（拆分后新文件）

### 改动内容

#### 7.1 布局重构（非录音状态）
```
[mic_icon] | [TextField 带边框 + hint] | [plus_button]
```

- 左侧：mic 图标按钮 → 长按开始录音
- 中间：TextField，边框 `OutlineInputBorder`，hint "按住说话或点击输入"
- 右侧：plus 图标按钮 → 弹出底部菜单

#### 7.2 Plus 按钮菜单
`showModalBottomSheet` 弹出包含 "联网搜索"：
- 已配置（DuckDuckGo 或 Key 非空）→ 可切换的 `Switch`
- 未配置 → 灰色不可用，点击提示 "请先在设置中配置"

#### 7.3 录音状态 UI
按住 mic 后：
- 输入框隐藏 → 显示绿色大按钮 "松开发送，上滑取消"
- 按钮上方：动态点状波形图（7 个点，随振幅变化）
- 上滑取消：`onLongPressMoveUpdate` 检测偏移量

#### 7.4 键盘输入发送修复
- 发送前检查 `chatProvider.currentChat`，为 null 时自动调用 `createChatProvider.createChat()` 创建
- 发送中：禁用按钮
- 发送失败：SnackBar 错误提示

#### 7.5 波形图优化
- 波形点数：5→7
- 使用更平滑的动画

---

## Phase 8: 项目创建与导航流程优化

### 涉及文件
- `lib/utils/dialogs.dart`

### 改动内容
1. `showCreateProjectDialog` 中创建成功后，使用 `context.go('/chat')` 导航到聊天页
2. 聊天页已通过 `ProjectProvider.currentProject` 携带 project 上下文
3. ChatScreen 的 AppBar 在 `currentProject != null` 时显示 project 名称
4. 在 /chat 路由下会自动加载对应 project 的聊天记录

### 验证
- 创建 project 后自动跳转到聊天页，上下文正确
- 聊天记录属于该 project

---

## 影响范围总表

| 需求 | 文件 | 改动量 |
|------|------|--------|
| 侧边栏头部 | `app_drawer.dart` | 小 |
| 代码拆分 | `chat_screen.dart` + 4 个新文件 | 大 |
| 语速范围 | `settings_screen.dart` | 小 |
| 状态提示 | `settings_screen.dart` | 小 |
| 自动保存 | `settings_screen.dart` | 中等 |
| 位置修正 | `voice_composer.dart` | 小 |
| 输入框优化+键盘修复 | `voice_composer.dart` | 大 |
| 项目导航 | `dialogs.dart` | 小 |

## 实施顺序
1. Phase 1（侧边栏头部精简）→ 2（代码拆分）
2. Phase 3（语速）→ 4（状态提示）→ 5（自动保存）
3. Phase 6（位置修正）→ 7（输入框重写+键盘修复）
4. Phase 8（项目导航）