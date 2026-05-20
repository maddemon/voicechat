# VoiceChat App - 代码智能体指南

Flutter语音聊天应用，支持蓝牙耳机、ASR(SherpaOnnx)、TTS、LLM对话。

## 构建/格式化/分析

```bash
flutter pub get                    # 获取依赖
flutter run                        # 运行应用
flutter build apk --release       # 构建APK
dart format .                      # 代码格式化
flutter analyze                    # 静态分析
dart run drift_dev                 # Drift数据库代码生成
dart run build_runner build --delete-conflicting-outputs  # Mock代码生成
flutter clean && flutter pub get   # 清除缓存
```

提交前必须通过：`dart format . && flutter analyze && flutter test`

## 测试

```bash
flutter test                                    # 全部测试
flutter test test/services/asr_service_test.dart  # 单个测试文件
flutter test --name "AsrService 测试"            # 按名称过滤
flutter test test/widgets/chat_bubble_test.dart  # Widget测试
flutter test integration_test/                  # 集成测试
flutter test --coverage                         # 覆盖率
```

Mock必须用build_runner生成，禁止手写：
```dart
@GenerateMocks([ChatRepository, ASRService])
void main() { /* import 'xxx_test.mocks.dart'; */ }
```

## 代码风格

**命名**：文件`snake_case.dart`，类`PascalCase`，方法/变量`camelCase`，常量`UPPER_SNAKE_CASE`
**组件后缀**：Provider→`XxxProvider`，Service→`XxxService`，Repository→`XxxRepository`，DAO→`XxxDao`
**导入顺序**：Flutter SDK → 第三方包 → 项目内部（浅到深）
**格式**：2空格缩进，80字符行宽，尾随逗号，优先const，显式类型注解，`required`标注必需参数，`late`标注延迟初始化
**错误处理**：统一try/catch，用户可见错误用中文，DioException转为AppError

## MVVM分层（严格约束）

```
Views → 只做UI渲染，不调数据库/API
Providers → 管理UI状态，调Repositories/DAOs（不直接调Services）
Repositories → 聚合Services，做数据转换/缓存/重试
Services → 封装外部API，返回原始数据
DAOs → 封装数据库操作（Drift）
```

## 技术栈锁定

| 领域 | 必须用 | 禁止 |
|------|--------|------|
| HTTP | dio | http包 |
| 数据库 | drift | sqflite |
| 路由 | go_router | Navigator.push |
| 状态管理 | Provider | - |
| 语音识别 | SherpaOnnx | 科大讯飞 |
| TTS | flutter_tts | - |
| 录音 | record | - |
| 蓝牙 | flutter_blue_plus | - |
| SSE | dio ResponseType.stream | http包 |
| DI | get_it | - |

## 提交规范

格式：`[类型] 简要描述`（如 `[feat] 添加蓝牙录音功能`、`[fix] 修复ASR内存泄漏`）
API Key禁止硬编码，临时文件放`tmp/`目录