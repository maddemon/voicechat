# Phase 4：Project 系统

> 目标：支持创建/切换不同主题的对话空间。
> 预估时间：2-3 天

---

## 4.1 初始化 drift 数据库

- [ ] 定义 Projects 和 Messages 表
- [ ] 数据库版本管理
- [ ] 生成 drift 代码：`flutter pub run build_runner build`

---

## 4.2 实现 ProjectRepository

- [ ] `create(project)` — 创建 Project
- [ ] `update(project)` — 更新 Project
- [ ] `delete(id)` — 删除 Project
- [ ] `getAll()` — 获取所有 Project
- [ ] `getById(id)` — 获取单个 Project

---

## 4.3 实现 MessageRepository

- [ ] `insert(message)` — 插入消息
- [ ] `getByProjectId(projectId, limit, offset)` — 分页查询
- [ ] `deleteByProjectId(projectId)` — 删除 Project 下所有消息

---

## 4.4 实现 ProjectListScreen

- [ ] ListView 展示所有 Project
- [ ] 每个 Project 显示名称、消息数、最后更新时间
- [ ] 左滑删除（带确认对话框）
- [ ] 点击进入对话

---

## 4.5 实现 ProjectFormScreen

- [ ] 名称输入（必填）
- [ ] System Prompt 输入（多行文本，可选）
- [ ] 保存/取消按钮
- [ ] 表单验证

---

## 4.6 实现 ProjectSelector 组件

- [ ] ChatScreen 顶部显示当前 Project 名称
- [ ] 点击弹出下拉列表切换 Project
- [ ] 切换时加载对应聊天记录
- [ ] 无 Project 时提示创建

---

## 4.7 消息与 Project 关联

- [ ] 发送消息时自动关联当前 Project ID
- [ ] 切换 Project 时保存当前对话状态
- [ ] 每个 Project 独立维护上下文（历史消息）
- [ ] 删除 Project 时级联删除消息

---

## 完成标志

创建"小说创作"Project → 填入 System Prompt → 切换对话 → AI 按角色回答

---

## 常见问题

| 问题 | 解决 |
|------|------|
| drift 代码生成失败 | 确保 `build_runner` 和 `drift_dev` 版本匹配 |
| 数据库迁移报错 | 使用 `MigrationStrategy` 处理版本升级 |
| Project 切换后消息错乱 | 检查 Provider 是否正确刷新状态 |
| 删除 Project 后消息残留 | 确保外键约束设置 `ON DELETE CASCADE` |
