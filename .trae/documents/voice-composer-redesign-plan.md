# VoiceComposer 重构与欢迎页交互优化计划

## 概述

对 VoiceComposer（输入/语音组件）进行界面重构，并优化欢迎页的交互逻辑，解决4个用户痛点。

---

## 任务 1：发送按钮和 Plus 按钮移入输入框内部

### 当前问题
在文字输入模式下，[mic] [text_field] 在一个圆角容器内，但 [send] 和 [add_circle_outline] 按钮在外部的一个独立 `Row` 中。视觉上不连贯。

### 修改方案
在 `_buildTextInput` 方法中，将 [send_button] 和 [plus_button] 移入同一个 `Container`（带圆角边框的输入容器）内。layout 变为：
```
[mic_icon] [text_field (Expanded)] [expand_icon?] [send_button(↑)] [plus_button(+)]
```
- `crossAxisAlignment: CrossAxisAlignment.end` 保持不变
- Send 和 Plus 按钮使用 `Align(alignment: Alignment.bottomCenter)` 使其底部对齐
- 发送按钮图标改用 `Icons.arrow_upward_circle_outlined`（带圆圈的↑箭头，与 plus 的 `add_circle_outline` 风格一致）
- 删除旧的 `Row(mainAxisAlignment: MainAxisAlignment.end, ...)` 代码块

### 涉及文件
- `d:\Repos\LLM\lib\widgets\voice_composer.dart` → `_buildTextInput` 方法

---

## 任务 2：键盘模式下自动增高 + 展开功能，保留手动换行

### 当前问题
1. 输入框当前支持 `TextInputAction.newline` + `TextInputType.multiline`（Enter=换行）→ **保留此行为**
2. 展开/收起功能当前基于 `needsMaximize`（始终为 true），逻辑不够精准

### 修改方案

#### 2a. 保留手动换行能力
- 保留 `textInputAction: TextInputAction.newline`
- 保留 `keyboardType: TextInputType.multiline`
- Enter 插入换行，用户可自由换行输入
- **发送只能通过点击发送按钮**，不接受 `onSubmitted` 发送

#### 2b. 自动增高（1→5行）
- 保留现有 `_currentMaxLines` 监听机制
- 文字内容变化时，通过 `textController.text.split('\n').length` 计算实际行数
- 随着换行增多，输入框从1行自动增高，最高5行
- 超过5行的文字依然输入，但输入框不再继续增高（滚动或隐藏溢出）

#### 2c. 展开/收起图标
- 当输入框达到最大高度（`_currentMaxLines >= 5`）时，在 TextField 右上角显示展开图标（`Icons.open_in_full`）
- 点击后：输入框高度扩展至 AppBar 底部下方（全屏高度减去 AppBar 和底部安全区）
- 再次点击：收缩回 5 行最大高度
- 展开状态下 `maxLines: null`（无限），收起时恢复为 `_maxLines`（5）

### 涉及文件
- `d:\Repos\LLM\lib\widgets\voice_composer.dart`

---

## 任务 3：语音录制 UI 独立为单独组件

### 当前问题
语音录制状态（波形+录音按钮）是 `VoiceComposer` 内部通过 `Opacity`/`IgnorePointer` 三层叠放实现的。这导致：
- 录制 UI 高度受限于输入框区域，不够大
- 代码复杂，三层 Opacity 切换
- 无法独立覆盖/遮挡输入框

### 修改方案

#### 3a. 新建 `VoiceRecordingOverlay` 组件
- 新建文件 `d:\Repos\LLM\lib\widgets\voice_recording_overlay.dart`
- 独立的 StatefulWidget，接收参数：
  - `RecordingProvider recordingProvider`
  - `VoidCallback? onSend` — 录音结束发送
  - `VoidCallback? onCancel` — 取消录音

#### 3b. 组件形态
- 使用 `AnimatedPositioned` 或 `AnimatedSlide` 从底部滑入
- 高度约 200-250px（远大于当前 56px 的录制按钮），覆盖输入框区域
- 中央大号波形动画（更大、更醒目的柱状条）
- 底部两个按钮：[取消]（左，红色） [发送]（右，绿色）
- 顶部有"上滑取消"提示文字
- 背景纯色/半透明

#### 3c. ChatScreen 集成
- `VoiceComposer` 移除录制状态的三层 Opacity/IgnorePointer 代码，只保留语音空闲模式 + 文字模式
- `ChatScreen` 中，用 `Stack` 在 `VoiceComposer` 区域叠加 `VoiceRecordingOverlay`
- 当 `recordingProvider.isRecording == true` 时显示 Overlay

#### 3d. 焦点处理
- 录音开始 → `_focusNode.unfocus()`（键盘收起）
- 录音结束 → 不自动聚焦（文字模式需用户手动切换）

### 涉及文件
- `d:\Repos\LLM\lib\widgets\voice_recording_overlay.dart`（新建）
- `d:\Repos\LLM\lib\widgets\voice_composer.dart`（移除录制三层叠加代码）
- `d:\Repos\LLM\lib\screens\chat_screen.dart`（集成 Overlay）

---

## 任务 4：欢迎页输入发送后自动创建聊天

### 当前问题
欢迎页（`WelcomeView`）展示时，`currentChat == null`，底部输入框可见。虽然 `_sendMessage` 已支持自动创建聊天，但用户在欢迎页需要意识到可以直接输入发送，无需先点"新对话"。目前 UI 上 WelcomeView 和输入框之间缺少明确的引导暗示。

### 修改方案

#### 4a. 用户在欢迎页开始输入时自动创建新聊天
- 在 `ChatScreen` 中 `_textController.addListener` 检查：
  - 如果 `currentChat == null`
  - 且 `_textController.text.isNotEmpty`
  - 则调用 `chatProvider.createChat()`
  - 然后 `_loadCurrentMessages()`（进入 _EmptyChatView 或聊天模式）

#### 4b. `_sendMessage` 兜底
- 保留 `if (currentChat == null) createChat` 作为兜底逻辑

#### 4c. 欢迎页 hint 文字优化
- `VoiceComposer` 新增 `hintText` 参数
- `ChatScreen` 中当 `currentChat == null` 时传入 `"输入内容，自动创建新对话"`，否则传入 `"输入消息..."`

### 涉及文件
- `d:\Repos\LLM\lib\screens\chat_screen.dart`（添加 textController listener）
- `d:\Repos\LLM\lib\widgets\voice_composer.dart`（新增 `hintText` 参数）

---

## 变更清单汇总

| # | 文件 | 操作 | 描述 |
|---|------|------|------|
| 1 | `voice_composer.dart` | 修改 | 发送(↑圆圈)/Plus 按钮移入输入框容器 |
| 2 | `voice_composer.dart` | 修改 | 保留换行、自动增高、展开图标逻辑优化 |
| 3 | `voice_recording_overlay.dart` | **新建** | 独立语音录制大组件 |
| 4 | `voice_composer.dart` | 修改 | 移除录制状态的三层 Opacity 代码 |
| 5 | `chat_screen.dart` | 修改 | Stack 集成 VoiceRecordingOverlay |
| 6 | `chat_screen.dart` | 修改 | 监听输入框自动创建聊天 |
| 7 | `voice_composer.dart` | 修改 | 新增 hintText 参数 |
| 8 | `mvp-plan.md` | 修改 | 更新 Phase 进度 |

---

## 验证方式

1. **构建检查**：`flutter analyze` 无错误
2. **UI 验证**：
   - 发送按钮为带圆圈↑箭头，Plus 为带圆圈+，两者都在输入框右端内部
   - 键盘模式下 Enter 换行，输入框自动增高达5行
   - 5行时右上角出现展开图标，点击展开/收起正常
   - 按住说话 → 弹出独立大录制 UI，松手发送/上滑取消
   - 欢迎页直接输入发送，自动创建聊天并跳转