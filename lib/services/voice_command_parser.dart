import 'package:flutter/foundation.dart';

enum VoiceCommand {
  newTopic,
  adjustSpeed,
  stopSpeaking,
  resumeSpeaking,
  switchProject
}

enum SpeedDirection { faster, slower }

class VoiceCommandResult {
  final VoiceCommand command;
  final SpeedDirection? speedDirection;
  final String? projectName;

  const VoiceCommandResult(this.command,
      {this.speedDirection, this.projectName});
}

class VoiceCommandParser {
  static const _maxLength = 15;

  static const _switchToPrefixes = ['切换到', '切换', '换到', '换'];

  static const _switchWithoutName = {
    '切换主题',
    '换个主题',
    '换主题',
    '切换项目',
    '换个项目',
    '换项目',
  };

  static const _newTopicKeywords = {
    '新话题',
    '新建对话',
    '新对话',
    '重新开始',
    '重来',
    '新聊天',
    '新建聊天',
    '换个话题',
    '清空对话',
    '清空聊天',
    '清除对话',
    '清空历史',
    '开个新话题',
    '开新话题',
    '开始新话题',
    '开始新对话',
    '创建新对话',
    '创建新话题',
    '新建话题',
    '换个话题吧',
    '换话题',
    '从头开始',
  };

  static const _adjustSpeedFasterKeywords = {
    '快一点',
    '再快一点',
    '更快',
    '语速快点',
    '加速',
    '快点',
    '再快点',
  };

  static const _adjustSpeedSlowerKeywords = {
    '慢一点',
    '再慢一点',
    '更慢',
    '语速慢点',
    '减速',
    '慢点',
    '再慢点',
  };

  static const _stopSpeakingKeywords = {
    '别说了',
    '闭嘴',
    '停止',
    '别念了',
    '静音',
    '别播了',
    '停下',
    '别吵',
    '住嘴',
  };

  static const _resumeSpeakingKeywords = {
    '继续',
    '继续念',
    '继续读',
    '开始播放',
    '播报',
    '继续播放',
    '接着念',
    '接着读',
    '接着播放',
  };

  static VoiceCommandResult? parse(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > _maxLength) return null;

    final result = _matchSwitchProject(trimmed) ??
        _exactMatch(trimmed) ??
        _containsMatch(trimmed) ??
        _editDistanceMatch(trimmed);

    if (result != null) {
      debugPrint(
        '[VoiceCommandParser] 匹配: ${result.command.name}'
        '${result.speedDirection != null ? ' ${result.speedDirection!.name}' : ''}'
        '${result.projectName != null ? ' projectName="${result.projectName}"' : ''}'
        ' text="$trimmed"',
      );
    }
    return result;
  }

  static VoiceCommandResult? _matchSwitchProject(String text) {
    if (_switchWithoutName.contains(text)) {
      return const VoiceCommandResult(VoiceCommand.switchProject);
    }

    for (final prefix in _switchToPrefixes) {
      if (text.startsWith(prefix) && text.length > prefix.length) {
        final name = text.substring(prefix.length);
        if (name.isEmpty) {
          return const VoiceCommandResult(VoiceCommand.switchProject);
        }
        return VoiceCommandResult(VoiceCommand.switchProject,
            projectName: name);
      }
    }

    return null;
  }

  static VoiceCommandResult? _exactMatch(String text) {
    if (_newTopicKeywords.contains(text)) {
      return const VoiceCommandResult(VoiceCommand.newTopic);
    }
    if (_adjustSpeedFasterKeywords.contains(text)) {
      return const VoiceCommandResult(
        VoiceCommand.adjustSpeed,
        speedDirection: SpeedDirection.faster,
      );
    }
    if (_adjustSpeedSlowerKeywords.contains(text)) {
      return const VoiceCommandResult(
        VoiceCommand.adjustSpeed,
        speedDirection: SpeedDirection.slower,
      );
    }
    if (_stopSpeakingKeywords.contains(text)) {
      return const VoiceCommandResult(VoiceCommand.stopSpeaking);
    }
    if (_resumeSpeakingKeywords.contains(text)) {
      return const VoiceCommandResult(VoiceCommand.resumeSpeaking);
    }
    return null;
  }

  static VoiceCommandResult? _containsMatch(String text) {
    for (final kw in _stopSpeakingKeywords) {
      if (text.contains(kw)) {
        return const VoiceCommandResult(VoiceCommand.stopSpeaking);
      }
    }
    for (final kw in _resumeSpeakingKeywords) {
      if (text.contains(kw)) {
        return const VoiceCommandResult(VoiceCommand.resumeSpeaking);
      }
    }
    for (final kw in _adjustSpeedFasterKeywords) {
      if (text.contains(kw)) {
        return const VoiceCommandResult(
          VoiceCommand.adjustSpeed,
          speedDirection: SpeedDirection.faster,
        );
      }
    }
    for (final kw in _adjustSpeedSlowerKeywords) {
      if (text.contains(kw)) {
        return const VoiceCommandResult(
          VoiceCommand.adjustSpeed,
          speedDirection: SpeedDirection.slower,
        );
      }
    }
    for (final kw in _newTopicKeywords) {
      if (text.contains(kw)) {
        return const VoiceCommandResult(VoiceCommand.newTopic);
      }
    }
    return null;
  }

  static VoiceCommandResult? _editDistanceMatch(String text) {
    for (final kw in _stopSpeakingKeywords) {
      if (levenshteinDistance(text, kw) <= 1) {
        return const VoiceCommandResult(VoiceCommand.stopSpeaking);
      }
    }
    for (final kw in _resumeSpeakingKeywords) {
      if (levenshteinDistance(text, kw) <= 1) {
        return const VoiceCommandResult(VoiceCommand.resumeSpeaking);
      }
    }
    for (final kw in _adjustSpeedFasterKeywords) {
      if (levenshteinDistance(text, kw) <= 1) {
        return const VoiceCommandResult(
          VoiceCommand.adjustSpeed,
          speedDirection: SpeedDirection.faster,
        );
      }
    }
    for (final kw in _adjustSpeedSlowerKeywords) {
      if (levenshteinDistance(text, kw) <= 1) {
        return const VoiceCommandResult(
          VoiceCommand.adjustSpeed,
          speedDirection: SpeedDirection.slower,
        );
      }
    }
    for (final kw in _newTopicKeywords) {
      if (levenshteinDistance(text, kw) <= 1) {
        return const VoiceCommandResult(VoiceCommand.newTopic);
      }
    }
    return null;
  }

  static int levenshteinDistance(String a, String b) {
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    var prev = List.generate(b.length + 1, (i) => i);
    var curr = List.filled(b.length + 1, 0);

    for (var i = 0; i < a.length; i++) {
      curr[0] = i + 1;
      for (var j = 0; j < b.length; j++) {
        final cost = a[i] == b[j] ? 0 : 1;
        curr[j + 1] = _min3(curr[j] + 1, prev[j + 1] + 1, prev[j] + cost);
      }
      final temp = prev;
      prev = curr;
      curr = temp;
    }
    return prev[b.length];
  }

  static int _min3(int a, int b, int c) {
    return a < b ? (a < c ? a : c) : (b < c ? b : c);
  }
}
