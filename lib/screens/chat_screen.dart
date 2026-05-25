import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../config/model_registry.dart';
import '../database/daos/provider_config_dao.dart';
import '../data/repositories/chat_repository/chat_stream.dart';
import '../domain/models/media_attachment.dart';
import '../domain/models/message.dart' as domain;
import '../injection.dart';
import '../providers/chat_provider.dart';
import '../providers/project_provider.dart';
import '../providers/recording_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/tts_provider.dart';
import '../providers/voice_chat_orchestrator.dart';
import '../providers/voice_chat_service_provider.dart';
import 'chat/chat_app_bar.dart';
import 'chat/chat_composer.dart';
import 'chat/chat_message_list.dart';
import 'chat/chat_streaming_mixin.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with ChatStreamingMixin {
  @override
  late InMemoryChatController chatController;
  @override
  final ScrollController scrollController = ScrollController();
  final _currentUser = const User(id: 'user');
  final _agent = const User(id: 'agent');
  final TextEditingController textController = TextEditingController();
  final FocusNode focusNode = FocusNode();
  final GlobalKey composerKey = GlobalKey();
  List<MediaAttachment> _pendingMedia = [];

  @override
  ChatState previousState = ChatState.idle;
  @override
  String previousTitle = '';
  bool isComposerMaximized = false;
  @override
  bool deepThinkingEnabled = false;

  static const _streamingMessageId = '_streaming_';

  @override
  String get streamingMessageId => _streamingMessageId;

  @override
  void initState() {
    super.initState();
    chatController = InMemoryChatController();
    final settingsProvider = context.read<SettingsProvider>();
    deepThinkingEnabled = settingsProvider.settings.deepThinkingEnabled;
    dev.log(
        '[ChatScreen] initState - model: ${settingsProvider.settings.model}, deepThinking: $deepThinkingEnabled',
        name: 'Debug');
    initStreamListener();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chatProvider = context.read<ChatProvider>();
      final projectProvider = context.read<ProjectProvider>();
      final model = settingsProvider.settings.model;
      chatProvider
          .setMaxContextTokens(ModelRegistry.get(model).maxContextTokens);
      chatProvider.loadChats(projectProvider.currentProject.id);
      if (chatProvider.currentChat != null) {
        loadCurrentMessages();
      }
    });
  }

  @override
  VoidCallback get onLoadCurrentMessages => loadCurrentMessages;

  @override
  Function(ChatProvider) get onSpeakLastAssistantMessage =>
      _speakLastAssistantMessage;

  void loadCurrentMessages() {
    final chatProvider = context.read<ChatProvider>();
    final isStreaming = chatProvider.state == ChatState.streaming;

    final uiMessages = chatProvider.messages.map(toChatUiMessage).toList();

    if (isStreaming) {
      final hasStreamingMsg =
          uiMessages.any((m) => m.id == _streamingMessageId);
      if (!hasStreamingMsg) {
        uiMessages.add(TextMessage(
          id: _streamingMessageId,
          authorId: _agent.id,
          createdAt: DateTime.now().toUtc(),
          text: '',
        ));
      }
    }

    chatController.setMessages(uiMessages);
  }

  TextMessage toChatUiMessage(domain.ChatMessage msg) {
    return TextMessage(
      id: msg.id,
      authorId:
          msg.role == domain.MessageRole.user ? _currentUser.id : _agent.id,
      createdAt: msg.timestamp.toUtc(),
      text: msg.content,
    );
  }

  Future<bool> _ensureApiKey() async {
    final settingsProvider = context.read<SettingsProvider>();
    final model = settingsProvider.currentModel;
    final dao = getIt<ProviderConfigDao>();

    dev.log('检查 API Key - 当前模型: $model', name: 'ChatScreen');

    final config = await dao.getByModelId(model);

    if (config == null) {
      dev.log('未找到模型 $model 的配置', name: 'ChatScreen');
      // 列出所有已配置的模型
      final allConfigs = await dao.getAll();
      dev.log(
          '已配置的厂商: ${allConfigs.map((c) => '${c.name} (models: ${c.modelIds.join(",")})').join(', ')}',
          name: 'ChatScreen');
    } else {
      dev.log('找到配置 - 厂商: ${config.name}, API Key 长度: ${config.apiKey.length}',
          name: 'ChatScreen');
    }

    if (config == null || config.apiKey.isEmpty) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在设置中配置 API Key')),
      );
      return false;
    }
    context
        .read<ChatProvider>()
        .updateApiKey(config.apiKey, baseUrl: config.baseUrl);
    return true;
  }

  bool get _supportsMultimodal {
    final settingsProvider = context.read<SettingsProvider>();
    return ModelRegistry.supportsMultimodal(settingsProvider.currentModel);
  }

  Future<void> sendMessage(String text) async {
    if (text.trim().isEmpty && _pendingMedia.isEmpty) return;

    context.read<TtsProvider>().stop();

    final chatProvider = context.read<ChatProvider>();
    final projectProvider = context.read<ProjectProvider>();

    if (!await _ensureApiKey()) return;

    if (chatProvider.currentChat == null) {
      await chatProvider.createChat(
          projectId: projectProvider.currentProject.id);
    }

    textController.clear();

    // 获取暂存的媒体并清空
    final media = List<MediaAttachment>.from(_pendingMedia);
    setState(() {
      _pendingMedia.clear();
    });

    try {
      final settingsProvider = context.read<SettingsProvider>();
      final deepThinkingEnabled = settingsProvider.settings.deepThinkingEnabled;
      final model = settingsProvider.settings.model;
      dev.log(
          '[ChatScreen] Sending message with model: $model, deepThinking: $deepThinkingEnabled',
          name: 'Debug');

      // 如果有媒体，使用多模态发送
      if (media.isNotEmpty) {
        await sendMultimodalMessage(text: text.trim(), media: media);
      } else {
        await chatProvider.sendMessage(
          project: projectProvider.currentProject,
          content: text.trim(),
          deepThinkingEnabled: deepThinkingEnabled,
          settings: settingsProvider.settings,
          focusDocument: chatProvider.focusDocument,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('发送失败: $e')),
      );
    }
  }

  Future<void> sendMultimodalMessage({
    required String text,
    required List<MediaAttachment> media,
  }) async {
    if (text.trim().isEmpty && media.isEmpty) return;

    context.read<TtsProvider>().stop();

    final chatProvider = context.read<ChatProvider>();
    final projectProvider = context.read<ProjectProvider>();

    if (!await _ensureApiKey()) return;

    if (chatProvider.currentChat == null) {
      await chatProvider.createChat(
          projectId: projectProvider.currentProject.id);
    }

    textController.clear();

    try {
      final chatId = chatProvider.currentChat!.id;
      final userMessage = await chatProvider.repository.saveUserMessage(
        chatId: chatId,
        content: text.trim(),
        media: media,
      );

      await chatProvider.repository.touchUpdatedAt(chatId);

      chatProvider.messages.add(userMessage);
      loadCurrentMessages();

      final model = context.read<SettingsProvider>().settings.model;
      final deepThinkingEnabled =
          context.read<SettingsProvider>().settings.deepThinkingEnabled;

      final history =
          chatProvider.messages.where((m) => m.id != userMessage.id).toList();

      final stream = chatProvider.repository.chatStreamWithTools(
        project: projectProvider.currentProject,
        history: history,
        userMessage: text.trim(),
        chatSummary: chatProvider.currentChat?.summary,
        projectSummary: projectProvider.currentProject.summary,
        deepThinkingEnabled: deepThinkingEnabled,
        defaultModel: model,
        focusDocument: chatProvider.focusDocument,
        contextInjectionEnabled:
            context.read<SettingsProvider>().settings.contextInjectionEnabled,
        currentChatId: chatId,
        currentUserMedia: media,
      );

      chatProvider.currentStreamingContent = '';
      chatProvider.currentStreamingReasoning = '';
      chatProvider.resetThinkTag();
      chatProvider.state = ChatState.streaming;
      chatProvider.notify();

      chatProvider.streamSubscription = stream.listen(
        (event) {
          // Same streaming handling as sendMessage
          switch (event) {
            case ChatTextEvent(:final token, :final isReasoning):
              if (isReasoning) {
                chatProvider.writeReasoningToBuffer(token);
              } else {
                chatProvider.writeTokenToBuffer(token);
              }
            case ChatUsageEvent(
                :final promptTokens,
                :final completionTokens,
                :final totalTokens,
                :final cachedTokens
              ):
              chatProvider.onUsageReceived(
                  promptTokens, completionTokens, totalTokens,
                  cachedTokens: cachedTokens);
            case ChatToolCallsStartedEvent(:final toolCalls):
              chatProvider.onToolCallsStarted(toolCalls);
            case ChatToolCallCompletedEvent(
                :final toolCallId,
                :final summary,
                :final detail,
                :final documentChange,
                :final options,
              ):
              String? questionText;
              if (detail != null && detail.startsWith('已向用户提问：')) {
                questionText = detail.substring('已向用户提问：'.length);
              }
              chatProvider.onToolCallCompleted(toolCallId, summary,
                  detail: detail,
                  documentChange: documentChange,
                  questionText: questionText,
                  options: options);
          }
          chatProvider.startTypingAnimation();
        },
        onDone: () async {
          if (chatProvider.streamSubscription == null) return;
          final savedCompletionTokens = chatProvider.completionTokens;
          final savedContextTokens = chatProvider.contextTokens;
          final savedCachedTokens = chatProvider.cachedTokens;
          final savedTotalPromptTokens = chatProvider.totalPromptTokens;
          await chatProvider.finalizeStreaming(isIncomplete: false);

          if (savedCompletionTokens > 0 || savedContextTokens > 0) {
            final lastAssistant = chatProvider.messages
                .where((m) => m.role == domain.MessageRole.assistant)
                .lastOrNull;
            if (lastAssistant != null) {
              final idx = chatProvider.messages
                  .indexWhere((m) => m.id == lastAssistant.id);
              if (idx >= 0) {
                chatProvider.messages[idx] = lastAssistant.copyWith(
                  completionTokens: savedCompletionTokens,
                  promptTokens: savedContextTokens,
                  cachedTokens: savedCachedTokens,
                  totalPromptTokens: savedTotalPromptTokens,
                );
              }
              await chatProvider.repository.updateMessageTokenUsage(
                messageId: lastAssistant.id,
                completionTokens: savedCompletionTokens,
                promptTokens: savedContextTokens,
                cachedTokens: savedCachedTokens,
                totalPromptTokens: savedTotalPromptTokens,
              );
            }
          }
          loadCurrentMessages();
        },
        onError: (error, stackTrace) async {
          await chatProvider.finalizeStreaming(isIncomplete: true);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('发送失败: $error')),
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('发送失败: $e')),
      );
    }
  }

  Future<void> _pickImageFromCamera() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.camera);
    if (image != null) {
      await _sendImage(image);
    }
  }

  Future<void> _pickImageFromGallery() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      await _sendImage(image);
    }
  }

  Future<void> _sendImage(XFile image) async {
    final bytes = await image.readAsBytes();
    final base64Data = base64Encode(bytes);
    final extension = image.path.split('.').last.toLowerCase();
    final mediaType = extension == 'png' ? 'image/png' : 'image/jpeg';

    setState(() {
      _pendingMedia.add(
        MediaAttachment(
          type: 'image',
          data: base64Data,
          mediaType: mediaType,
          filename: image.name,
        ),
      );
    });

    // 聚焦到输入框，让用户输入文字
    focusNode.requestFocus();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles();
    if (result != null && result.files.isNotEmpty) {
      final file = result.files.first;
      Uint8List? bytes;
      if (file.bytes != null) {
        bytes = file.bytes;
      } else if (file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      if (bytes != null) {
        final base64Data = base64Encode(bytes);
        setState(() {
          _pendingMedia.add(
            MediaAttachment(
              type: 'file',
              data: base64Data,
              mediaType: file.extension != null
                  ? 'application/${file.extension}'
                  : 'application/octet-stream',
              filename: file.name,
            ),
          );
        });

        // 聚焦到输入框，让用户输入文字
        focusNode.requestFocus();
      }
    }
  }

  Future<void> _handleVoiceSend() async {
    final recordingProvider = context.read<RecordingProvider>();
    if (!recordingProvider.isRecording) {
      recordingProvider.hideRecordingUI();
      return;
    }

    final audioPath = await recordingProvider.stopRecording();
    if (audioPath == null || !mounted) return;

    final projectProvider = context.read<ProjectProvider>();
    final chatProvider = context.read<ChatProvider>();

    if (!await _ensureApiKey()) return;

    if (chatProvider.currentChat == null) {
      await chatProvider.createChat(
          projectId: projectProvider.currentProject.id);
    }

    chatProvider.setPendingAudioState(audioPath);
    loadCurrentMessages();
    setState(() {});

    String recognizedText;
    try {
      recognizedText =
          await context.read<VoiceChatOrchestrator>().recognizeFile(audioPath);
    } catch (e) {
      if (!mounted) return;
      chatProvider.clearPendingAudioState();
      loadCurrentMessages();
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('语音识别失败: $e')),
      );
      return;
    }

    if (!mounted) return;

    if (recognizedText.trim().isEmpty) {
      chatProvider.clearPendingAudioState();
      loadCurrentMessages();
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('未识别到语音内容')),
      );
      return;
    }

    chatProvider.clearPendingAudioState();
    loadCurrentMessages();
    setState(() {});
    await sendMessage(recognizedText.trim());
  }

  void _speakLastAssistantMessage(ChatProvider provider) {}

  Future<void> _handleNewChat() async {
    final chatProvider = context.read<ChatProvider>();

    chatProvider.clearCurrentChat();
    if (!context.mounted) return;
    chatController.setMessages([]);
  }

  @override
  void dispose() {
    disposeStreaming();
    chatController.dispose();
    textController.dispose();
    focusNode.dispose();
    scrollController.dispose();
    super.dispose();
  }

  Widget _buildMediaPreview() {
    if (_pendingMedia.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: _pendingMedia.asMap().entries.map((entry) {
            final index = entry.key;
            final media = entry.value;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Stack(
                children: [
                  if (media.type == 'image')
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        base64Decode(media.data),
                        width: 80,
                        height: 80,
                        fit: BoxFit.cover,
                      ),
                    )
                  else
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.insert_drive_file, size: 32),
                          const SizedBox(height: 4),
                          Text(
                            media.filename ?? '文件',
                            style: const TextStyle(fontSize: 10),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  Positioned(
                    top: -4,
                    right: -4,
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _pendingMedia.removeAt(index);
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isStreaming =
        context.watch<ChatProvider>().state == ChatState.streaming;

    return GestureDetector(
      onTap: () {
        focusNode.unfocus();
      },
      behavior: HitTestBehavior.translucent,
      child: Scaffold(
        appBar: ChatAppBar(
          onNewChat: _handleNewChat,
        ),
        body: Column(
          children: [
            Expanded(
              child: ChatMessageList(
                chatController: chatController,
                scrollController: scrollController,
                currentUser: _currentUser,
                agent: _agent,
                streamingMessageId: _streamingMessageId,
                onNewChat: _handleNewChat,
                onLoadCurrentMessages: loadCurrentMessages,
                onOptionSelected: (label) => sendMessage(label),
              ),
            ),
            _buildMediaPreview(),
            ChatComposer(
              textController: textController,
              focusNode: focusNode,
              isStreaming: isStreaming,
              composorKey: composerKey,
              onMaximizeChanged: (maximized) {
                setState(() {
                  isComposerMaximized = maximized;
                });
              },
              onSend: (text) async => sendMessage(text),
              onStop: () => context.read<ChatProvider>().cancelStreaming(),
              onVoiceStart: () async {
                final orchestrator = context.read<VoiceChatOrchestrator>();
                final serviceProvider =
                    context.read<VoiceChatServiceProvider>();
                if (serviceProvider.isInConversationMode) {
                  await orchestrator.pauseVdaForVoiceKeyboard();
                }
                context.read<TtsProvider>().stop();
                context.read<RecordingProvider>().startRecording();
              },
              onVoiceEnd: () async {
                await _handleVoiceSend();
                final orchestrator = context.read<VoiceChatOrchestrator>();
                final serviceProvider =
                    context.read<VoiceChatServiceProvider>();
                if (serviceProvider.isInConversationMode) {
                  await orchestrator.resumeVdaForVoiceKeyboard();
                }
              },
              deepThinkingEnabled: deepThinkingEnabled,
              onDeepThinkingChanged: (value) async {
                final settingsProvider = context.read<SettingsProvider>();
                await settingsProvider.updateDeepThinkingEnabled(value);
                if (mounted) {
                  setState(() {
                    deepThinkingEnabled = value;
                  });
                }
              },
              supportsMultimodal: _supportsMultimodal,
              onCameraCapture: _pickImageFromCamera,
              onImagePicker: _pickImageFromGallery,
              onFilePicker: _pickFile,
            ),
          ],
        ),
      ),
    );
  }
}
