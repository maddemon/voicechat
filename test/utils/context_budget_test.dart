import 'package:flutter_test/flutter_test.dart';
import 'package:voicechat_app/config/model_registry.dart';
import 'package:voicechat_app/utils/context_budget.dart';

void main() {
  group('ModelRegistry 测试', () {
    test('get 应返回已注册的模型', () {
      final flash = ModelRegistry.get('deepseek-v4-flash');
      expect(flash.id, 'deepseek-v4-flash');
      expect(flash.maxContextTokens, 1000000);
      expect(flash.maxOutputTokens, 384000);
      expect(flash.supportsCache, true);

      final pro = ModelRegistry.get('deepseek-v4-pro');
      expect(pro.id, 'deepseek-v4-pro');
      expect(pro.maxContextTokens, 1000000);
    });

    test('get 应对未知模型返回保守默认值', () {
      final unknown = ModelRegistry.get('gpt-4o');
      expect(unknown.id, 'unknown');
      expect(unknown.maxContextTokens, 32000);
      expect(unknown.maxOutputTokens, 4096);
      expect(unknown.supportsCache, false);
    });

    test('all 应返回所有已注册模型', () {
      final all = ModelRegistry.all;
      expect(all.length, 2);
      expect(all.any((m) => m.id == 'deepseek-v4-flash'), true);
      expect(all.any((m) => m.id == 'deepseek-v4-pro'), true);
    });
  });

  group('ContextBudget 测试', () {
    late ContextBudget deepseekBudget;
    late ContextBudget smallBudget;

    setUp(() {
      deepseekBudget = ContextBudget(
        modelInfo: ModelRegistry.get('deepseek-v4-flash'),
      );
      smallBudget = ContextBudget(
        modelInfo: const ModelInfo(
          id: 'small',
          displayName: 'Small',
          providerId: 'test',
          baseUrl: 'https://api.test.com/v1',
          maxContextTokens: 32000,
          maxOutputTokens: 4096,
          supportsCache: false,
        ),
      );
    });

    test('DeepSeek 1M 上下文预算应为 15%', () {
      expect(deepseekBudget.maxInjectTokens, 150000);
    });

    test('小模型 32K 上下文预算应为 15%', () {
      expect(smallBudget.maxInjectTokens, 4800);
    });

    test('截断阈值应为 80% 上下文窗口', () {
      expect(deepseekBudget.truncationThreshold, 800000);
      expect(smallBudget.truncationThreshold, 25600);
    });

    test('预算分配比例：文档40% 记忆35% 其他25%', () {
      expect(deepseekBudget.documentIndexBudget, 60000);
      expect(deepseekBudget.memoryContextBudget, 52500);
      expect(deepseekBudget.otherChatBudget, 37500);
    });

    test('allocate 不超阈值时不应截断', () {
      final result = deepseekBudget.allocate(
        documentIndex: 'doc1: 摘要1\ndoc2: 摘要2',
        memoryContext: '记忆内容',
        otherChatSummaries: '对话1: 摘要',
        historyTokens: 1000,
      );
      expect(result.truncated, false);
      expect(result.documentIndex, isNotEmpty);
    });

    test('allocate 小模型+大内容时应截断', () {
      final longDoc = List.generate(100, (i) => 'doc$i: 很长的摘要内容').join('\n');
      final result = smallBudget.allocate(
        documentIndex: longDoc,
        memoryContext: '记忆',
        otherChatSummaries: '对话摘要',
        historyTokens: 25000,
      );
      expect(result.truncated, true);
    });

    test('allocate 文档概览优先保留', () {
      final doc = '核心文档: 最重要的内容';
      final result = smallBudget.allocate(
        documentIndex: doc,
        memoryContext: '',
        otherChatSummaries: '',
        historyTokens: 0,
      );
      expect(result.documentIndex, doc);
    });

    test('estimateTokens 粗略估算', () {
      final text = '这是一段测试文本';
      final tokens = smallBudget.estimateTokens(text);
      expect(tokens, greaterThan(0));
      expect(tokens, lessThan(text.length * 2));
    });
  });
}
