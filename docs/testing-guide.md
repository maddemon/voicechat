# 单元测试编写指南

## 1. Mock 生成（必须使用 build_runner）

❌ **禁止手动编写 Mock 类**，必须使用 `build_runner` 自动生成：

```dart
// 测试文件顶部添加注解
@GenerateMocks([ChatRepository, ASRService])
void main() {
  // 导入生成的 Mock 文件
  // import 'chat_provider_test.mocks.dart';
}
```

生成命令：
```bash
dart run build_runner build --delete-conflicting-outputs
```

## 2. Mockito 语法规范

```dart
// ✅ 正确：设置 Mock 返回值
when(repository.sendMessage(any)).thenAnswer((_) async => 'response');
when(repository.deleteChat(any)).thenAnswer((_) async => true);

// ✅ 正确：Mock void 函数
when(repository.clearHistory()).thenAnswer((_) async {});

// ✅ 正确：参数匹配
when(repository.sendMessage(argThat(isA<String>()))).thenAnswer((_) async => 'ok');
verify(repository.sendMessage('hello')).called(1);
```

## 3. 导入规范

测试文件必须导入：
1. 所有被测试类依赖的类（如 `Chat`, `Message` 等）
2. `package:mockito/annotations.dart` 和生成的 `.mocks.dart`
3. `package:flutter_test/flutter_test.dart`

## 4. 文件名规范

- 测试文件名：`{功能}_test.dart`（如 `chat_provider_test.dart`）
- ❌ 禁止使用 Dart 关键字（`new`, `class`, `test` 等）作为文件名
- 生成的 Mock 文件自动命名为 `{测试文件名}.mocks.dart`

## 5. 异步测试

```dart
// ✅ 正确：测试异步操作
test('测试异步方法', () async {
  when(repository.fetchData()).thenAnswer((_) async => expectedData);
  final result = await provider.loadData();
  expect(result, expectedData);
});

// ✅ 正确：测试 Stream
test('测试 Stream', () async {
  expectLater(provider.messageStream, emitsInOrder([msg1, msg2]));
});
```

## 6. 依赖注入测试（使用 get_it）

```dart
void main() {
  late MockChatRepository mockRepository;

  setUp(() {
    // 重置 get_it 容器
    get.reset();
    
    // 创建 Mock 对象
    mockRepository = MockChatRepository();
    
    // 注册到 get_it
    get.registerSingleton<ChatRepository>(mockRepository);
  });

  tearDown(() {
    get.reset();
  });
}
```

## 7. 常见错误清单

| 错误类型 | 原因 | 解决方案 |
|---------|------|----------|
| `TypeError: null is not a subtype of...` | Mock 方法未设置返回值 | 使用 `when().thenAnswer()` 设置返回值 |
| `Used type X in a MockSpec but X is not allowed` | 注解中引用了不允许的类型 | 只 Mock 抽象类/接口，不 Mock 具体实现类 |
| `Generator cannot find generator` | build_runner 未运行或生成失败 | 删除手动编写的 `.mocks.dart`，重新运行生成命令 |
| 测试文件找不到类 | 缺少 import | 检查并添加所有必要的 import |
| `The argument type 'X' can't be assigned` | 参数类型不匹配 | 使用 `argThat(isA<X>())` 或调整 Mock 设置 |

## 8. 验证步骤

每次编写测试后必须执行：
```bash
# 1. 生成 Mock 文件（如使用了 @GenerateMocks）
dart run build_runner build --delete-conflicting-outputs

# 2. 运行测试
flutter test

# 3. 检查静态分析
flutter analyze

# 4. 确认无临时文件残留
git status  # 不应有 *.txt 等垃圾文件
```
