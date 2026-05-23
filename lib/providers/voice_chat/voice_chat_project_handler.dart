import 'package:flutter/foundation.dart';
import 'package:openai_dart/openai_dart.dart' as oai;
import 'package:voicechat_app/config/app_config.dart';

import '../../data/repositories/chat_repository.dart';
import '../../domain/models/project.dart';
import '../../services/voice_command_parser.dart';
import '../chat_provider.dart' show ChatProvider;
import '../project_provider.dart';
import '../tts_provider.dart';

class VoiceChatProjectHandler {
  ChatRepository? _chatRepository;
  ProjectProvider? _projectProvider;
  TtsProvider? _ttsProvider;

  void bind({
    required ChatRepository chatRepository,
    required ProjectProvider projectProvider,
    required TtsProvider ttsProvider,
  }) {
    _chatRepository = chatRepository;
    _projectProvider = projectProvider;
    _ttsProvider = ttsProvider;
  }

  Future<void> handleSwitchProject(String? projectName) async {
    final projectProvider = _projectProvider;
    final ttsProvider = _ttsProvider;
    if (projectProvider == null || ttsProvider == null) return;

    final projects = projectProvider.projects;
    if (projects.isEmpty) {
      ttsProvider.speak('没有可用的主题').catchError((_) {});
      return;
    }

    if (projectName == null || projectName.isEmpty) {
      final names = projects.map((p) => p.name).join('、');
      ttsProvider.speak('你想切换到哪个主题？当前有：$names').catchError((_) {});
      return;
    }

    await matchProjectByLlm(projects, projectName);
  }

  Future<void> resolveProjectSwitch(String text) async {
    final projectProvider = _projectProvider;
    if (projectProvider == null) return;
    await matchProjectByLlm(projectProvider.projects, text);
  }

  Future<void> matchProjectByLlm(
    List<Project> projects,
    String query,
  ) async {
    final projectProvider = _projectProvider;
    final chatRepo = _chatRepository;
    final ttsProvider = _ttsProvider;
    if (projectProvider == null || chatRepo == null || ttsProvider == null) {
      return;
    }

    final currentProject = projectProvider.currentProject;
    final indexedNames = <String>[];
    for (var i = 0; i < projects.length; i++) {
      indexedNames.add('$i: "${projects[i].name}"');
    }
    final projectListText = indexedNames.join('\n');

    try {
      final response = await chatRepo.callLlmSync(
        messages: [
          oai.ChatMessage.system(
            '你是一个主题匹配助手。用户想切换到某个主题，请返回最匹配的编号。只返回数字，不要其他内容。',
          ),
          oai.ChatMessage.user(
            '用户说："$query"\n\n'
            '可用主题：\n$projectListText\n\n'
            '当前主题是："${currentProject.name}"。\n'
            '请返回最匹配的主题编号（仅数字），都不匹配返回 -1。',
          ),
        ],
        model: AppConfig.defaultModel,
        temperature: 0.0,
      );

      final match = RegExp(r'-?\d+').firstMatch(response.trim());
      if (match == null) {
        ttsProvider.speak('没找到匹配的主题').catchError((_) {});
        return;
      }

      final index = int.tryParse(match.group(0)!);
      if (index == null || index < 0 || index >= projects.length) {
        ttsProvider.speak('没找到匹配的主题').catchError((_) {});
        return;
      }

      final target = projects[index];
      projectProvider.setCurrentProject(target);
      ttsProvider.speak('已切换到${target.name}').catchError((_) {});
    } catch (e) {
      debugPrint('[Orchestrator] LLM项目匹配失败: $e');
      fuzzyMatchProject(projects, query);
    }
  }

  void fuzzyMatchProject(
    List<Project> projects,
    String query,
  ) {
    final projectProvider = _projectProvider;
    final ttsProvider = _ttsProvider;
    if (projectProvider == null || ttsProvider == null) return;

    var bestIndex = -1;
    var bestScore = 999;

    for (var i = 0; i < projects.length; i++) {
      final name = projects[i].name;
      if (name.contains(query) || query.contains(name)) {
        bestIndex = i;
        break;
      }
      final dist = VoiceCommandParser.levenshteinDistance(name, query);

      if (dist < bestScore) {
        bestScore = dist;
        bestIndex = i;
      }
    }

    if (bestIndex >= 0 && bestScore <= 3) {
      projectProvider.setCurrentProject(projects[bestIndex]);
      ttsProvider.speak('已切换到${projects[bestIndex].name}').catchError((_) {});
    } else {
      ttsProvider.speak('没找到匹配的主题').catchError((_) {});
    }
  }

  Future<void> ensureCurrentChat(
    ChatProvider? chatProvider,
  ) async {
    if (chatProvider == null) return;
    if (chatProvider.currentChat == null) {
      try {
        final projectProvider = _projectProvider;
        if (projectProvider == null) return;
        await chatProvider.createChat(
            projectId: projectProvider.currentProject.id);
        debugPrint('对话模式：自动创建新聊天 ${chatProvider.currentChat?.id}');
      } catch (e) {
        debugPrint('创建聊天失败: $e');
      }
    }
  }

  Future<void> handleNewTopic(
    ChatProvider? chatProvider,
  ) async {
    if (chatProvider == null) return;
    try {
      final projectProvider = _projectProvider;
      if (projectProvider == null) return;
      final projectId = projectProvider.currentProject.id;
      await chatProvider.createChat(projectId: projectId);
      debugPrint('[ProjectHandler] 新话题已创建');
    } catch (e) {
      debugPrint('[ProjectHandler] 创建新话题失败: $e');
    }
  }
}
