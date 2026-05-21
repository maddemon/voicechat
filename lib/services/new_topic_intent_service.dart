import 'package:flutter/foundation.dart';

class NewTopicIntentService {
  static const _maxInstructionLength = 15;

  static const _exactMatches = {
    '新话题',
    '新建对话',
    '新对话',
    '重新开始',
    '重来',
    '新聊天',
    '新建聊天',
  };

  static const _prefixPatterns = {
    '开个新话题',
    '开新话题',
    '开始新话题',
    '开始新对话',
    '创建新对话',
    '创建新话题',
    '新建话题',
    '换个话题',
    '换个话题吧',
    '换话题',
    '清空对话',
    '清空聊天',
    '清除对话',
    '清空历史',
    '从头开始',
  };

  bool isNewTopicIntent(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.length > _maxInstructionLength) return false;

    if (_exactMatches.contains(trimmed)) {
      debugPrint('[NewTopicIntent] 精确匹配: "$trimmed"');
      return true;
    }

    if (_prefixPatterns.contains(trimmed)) {
      debugPrint('[NewTopicIntent] 模式匹配: "$trimmed"');
      return true;
    }

    return false;
  }
}
