# Phase 4：Project 系统

> 目标：支持创建/切换不同主题的对话空间。
> 预估时间：2-3 天
> **状态：✅ 大部分完成（drift 数据库层仍为 stub）**

---

## 4.1 初始化 drift 数据库

- [x] 定义 Projects 和 Messages 表（tables.dart）
- [ ] 数据库版本管理
- [ ] 生成 drift 代码：`flutter pub run build_runner build`
- [ ] 实现 AppDatabase（当前为 stub）

---

## 4.2 实现 ProjectRepository

- [x] `create(project)` — 创建 Project
- [x] `update(project)` — 更新 Project
- [ ] `delete(id)` — 删除 Project（当前为 stub）
- [ ] `getAll()` — 获取所有 Project（当前为 stub）
- [ ] `getById(id)` — 获取单个 Project（当前为 stub）

---

## 4.3 实现 MessageRepository

- [ ] `insert(message)` — 插入消息（当前为 stub）
- [ ] `getByProjectId(projectId, limit, offset)` — 分页查询（当前为 stub）
- [ ] `deleteByProjectId(projectId)` — 删除 Project 下所有消息

---

## 4.4 实现 ProjectListScreen

- [x] ListView 展示所有 Project
- [x] 每个 Project 显示名称、system prompt
- [x] 右键菜单：设置（进入详情页）/ 删除
- [x] 点击进入对话
- [x] PopScope 返回键导航到聊天页

---

## 4.5 实现 ProjectDetailScreen

- [x] 名称输入（必填）
- [x] System Prompt 输入（多行文本，可选）
- [x] 文档上传（file_picker）
- [x] 文档列表（查看/删除）
- [x] 保存按钮

---

## 4.6 实现 ProjectSelector 组件

- [x] Drawer 中显示"当前对话"和 Projects 列表
- [x] 聊天记录区域（最近对话 + 最近 Projects，数量受限）
- [x] Projects 区域（最近 Projects，数量受限）
- [x] "查看更多"按钮导航到全部列表
- [x] 切换时加载对应聊天记录
- [x] 无 Project 时可聊天（默认"当前对话"）

---

## 4.7 消息与 Project 关联

- [x] 发送消息时自动关联当前 Project ID
- [x] 切换 Project 时保存当前对话状态
- [x] 每个 Project 独立维护上下文（历史消息）
- [x] 无 Project 时使用默认 Project（无需创建即可聊天）

---

## 完成标志

✅ 无需创建 Project 即可聊天 → 创建"小说创作"Project → 填入 System Prompt → 上传文档 → 切换对话 → AI 按角色回答

---

## 常见问题

| 问题 | 解决 |
|------|------|
| drift 代码生成失败 | 确保 `build_runner` 和 `drift_dev` 版本匹配 |
| 数据库迁移报错 | 使用 `MigrationStrategy` 处理版本升级 |
| Project 切换后消息错乱 | 检查 Provider 是否正确刷新状态 |
| 删除 Project 后消息残留 | 确保外键约束设置 `ON DELETE CASCADE` |