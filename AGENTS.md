# VoiceChat App 项目规则

## 1. 技术栈锁定

| 领域     | 强制选型                   | 禁止           |
| -------- | -------------------------- | -------------- |
| HTTP     | dio                        | http 包        |
| 数据库   | drift                      | sqflite 裸写   |
| 路由     | go_router                  | Navigator.push |
| 状态管理 | Provider                   | -              |
| 录音     | record                     | -              |
| TTS      | flutter_tts                | -              |
| 蓝牙     | flutter_blue_plus          | -              |
| 后台音频 | audio_service + just_audio | -              |
| SSE 解析 | dio ResponseType.stream    | http 包        |

详见 [tech-stack.md](file:///d:/Repos/LLM/docs/tech-stack.md)

## 2. 目录结构

```
lib/
├── main.dart / app.dart
├── data/
│   ├── models/         # API 原始模型（ASR、LLM 响应等）
│   └── repositories/   # 仓库层：聚合 Services，转换数据，对外暴露领域模型
├── domain/
│   └── models/         # 干净领域模型（可选，简单项目可复用 data/models）
├── database/
│   ├── tables.dart     # drift 表定义
│   ├── database.dart   # 数据库初始化
│   └── daos/           # drift DAO
├── providers/          # ChangeNotifier（ViewModel），管理状态
├── services/           # 外部 API 封装（ASR、LLM、TTS、VAD）
├── screens/            # 页面（View）
├── widgets/            # 复用组件
└── utils/              # 工具函数
```

## 3. MVVM 分层约束

- **Views (Screens/Widgets)** → 只做 UI 渲染，不调数据库/API
- **Providers (ViewModels)** → 管理 UI 状态，调 Repositories/DAOs。不直接调 Services
- **Repositories** → 消费 Services，做模型转换/缓存/重试，对外暴露干净模型
- **Services** → 封装外部 API，返回原始数据
- **DAOs** → 封装数据库操作（drift）

详见 [architecture.md](file:///d:/Repos/LLM/docs/architecture.md)

## 4. 命名规范

- 文件：`snake_case.dart`
- 类：`PascalCase`
- 方法/变量：`camelCase`
- Provider：`XxxProvider`，Service：`XxxService`，DAO：`XxxDao`

## 5. 项目行为规则

- 完成 Phase 后更新 [mvp-plan.md](file:///d:/Repos/LLM/docs/mvp-plan.md) 进度
- 新增依赖前检查 tech-stack.md 选型
- 改数据模型同步更新 [data-model.md](file:///d:/Repos/LLM/docs/data-model.md)
- API Key 禁止硬编码，通过设置页输入
- 错误处理统一 try/catch，用户可见错误用中文
- 临时/日志文件必须放到 `tmp/` 目录，禁止提交到 git
- 单元测试编写规范详见 [testing-guide.md](file:///d:/Repos/LLM/docs/testing-guide.md)

## 6. 可用 Skills

| Skill                             | 触发场景            |
| --------------------------------- | ------------------- |
| flutter-setup-declarative-routing | 配置 go_router      |
| flutter-add-widget-test           | 写 Widget 测试      |
| flutter-add-integration-test      | 写集成测试          |
| flutter-add-widget-preview        | 加 @Preview 预览    |
| flutter-fix-layout-issues         | 修布局溢出/约束错误 |
