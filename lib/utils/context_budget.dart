import '../config/model_registry.dart';

class ContextInjectionResult {
  final String documentIndex;
  final String memoryContext;
  final String otherChatSummaries;
  final int maxHistoryTokens;
  final bool truncated;

  const ContextInjectionResult({
    required this.documentIndex,
    required this.memoryContext,
    required this.otherChatSummaries,
    required this.maxHistoryTokens,
    required this.truncated,
  });
}

class ContextBudget {
  final ModelInfo modelInfo;

  ContextBudget({required this.modelInfo});

  int get maxInjectTokens => (modelInfo.maxContextTokens * 0.15).toInt();

  int get truncationThreshold => (modelInfo.maxContextTokens * 0.80).toInt();

  int get documentIndexBudget => (maxInjectTokens * 0.40).toInt();

  int get memoryContextBudget => (maxInjectTokens * 0.35).toInt();

  int get otherChatBudget => (maxInjectTokens * 0.25).toInt();

  int estimateTokens(String text) {
    return (text.length / 1.5).ceil();
  }

  String _truncateToTokenBudget(String text, int budget) {
    final maxChars = (budget * 1.5).floor();
    if (text.length <= maxChars) return text;
    return text.substring(0, maxChars);
  }

  ContextInjectionResult allocate({
    required String documentIndex,
    required String memoryContext,
    required String otherChatSummaries,
    required int historyTokens,
  }) {
    var docIndex = documentIndex;
    var memContext = memoryContext;
    var otherChat = otherChatSummaries;
    var truncated = false;

    var injectTokens = estimateTokens(docIndex) +
        estimateTokens(memContext) +
        estimateTokens(otherChat);

    final totalWithHistory = injectTokens + historyTokens;

    if (totalWithHistory > truncationThreshold) {
      truncated = true;

      if (estimateTokens(otherChat) > otherChatBudget) {
        otherChat = _truncateToTokenBudget(otherChat, otherChatBudget);
      }

      if (injectTokens + historyTokens > truncationThreshold) {
        if (estimateTokens(memContext) > memoryContextBudget) {
          memContext = _truncateToTokenBudget(memContext, memoryContextBudget);
        }
      }

      injectTokens = estimateTokens(docIndex) +
          estimateTokens(memContext) +
          estimateTokens(otherChat);
    }

    if (estimateTokens(docIndex) > documentIndexBudget) {
      final lines = docIndex.split('\n');
      final kept = <String>[];
      var count = 0;
      for (final line in lines) {
        if (count + estimateTokens(line) > documentIndexBudget) break;
        kept.add(line);
        count += estimateTokens(line);
      }
      if (kept.length < lines.length) truncated = true;
      docIndex = kept.join('\n');
    }

    final remainingBudget =
        modelInfo.maxContextTokens - injectTokens - historyTokens;
    final maxHistoryTokens =
        (remainingBudget * 0.6).toInt().clamp(0, modelInfo.maxContextTokens);

    return ContextInjectionResult(
      documentIndex: docIndex,
      memoryContext: memContext,
      otherChatSummaries: otherChat,
      maxHistoryTokens: maxHistoryTokens,
      truncated: truncated,
    );
  }
}
