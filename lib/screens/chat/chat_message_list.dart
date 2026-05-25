import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:provider/provider.dart';

import '../../domain/models/message.dart' as domain;
import '../../domain/models/media_attachment.dart';
import '../../domain/models/thinking_step.dart';
import '../../domain/models/tool_call_status.dart';
import '../../providers/chat_provider.dart';
import '../../providers/project_provider.dart';
import '../../providers/tts_provider.dart';
import '../../utils/markdown_style_builder.dart';
import '../../utils/token_format.dart';
import '../../widgets/document_changes_panel.dart';
import '../../widgets/empty_chat_view.dart';
import '../../widgets/optimized_chat_list.dart';
import '../../widgets/project_home_view.dart';
import '../../widgets/thinking_panel.dart';
import '../../widgets/welcome_view.dart';

class ChatMessageList extends StatefulWidget {
  final InMemoryChatController chatController;
  final ScrollController scrollController;
  final User currentUser;
  final User agent;
  final String streamingMessageId;
  final VoidCallback onNewChat;
  final VoidCallback onLoadCurrentMessages;
  final void Function(String optionLabel)? onOptionSelected;

  const ChatMessageList({
    super.key,
    required this.chatController,
    required this.scrollController,
    required this.currentUser,
    required this.agent,
    required this.streamingMessageId,
    required this.onNewChat,
    required this.onLoadCurrentMessages,
    this.onOptionSelected,
  });

  @override
  State<ChatMessageList> createState() => _ChatMessageListState();
}

class _ChatMessageListState extends State<ChatMessageList> {
  @override
  void initState() {
    super.initState();
  }

  void _showImagePreview(BuildContext context, Uint8List imageBytes) {
    showDialog(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 5.0,
                child: Image.memory(
                  imageBytes,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            Positioned(
              top: 16,
              right: 16,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 32),
                onPressed: () => Navigator.of(dialogContext).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Consumer<ChatProvider>(
      builder: (context, chatProvider, _) {
        if (chatProvider.state == ChatState.loading &&
            widget.chatController.messages.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        final isStreaming = chatProvider.state == ChatState.streaming;

        if (chatProvider.messages.isEmpty && !isStreaming) {
          if (chatProvider.currentChat == null) {
            final project = context.watch<ProjectProvider>().currentProject;
            if (!project.isDefault) {
              return ProjectHomeView(
                project: project,
                onNewChat: widget.onNewChat,
                onChatSelected: () {
                  widget.onLoadCurrentMessages();
                  setState(() {});
                },
              );
            }
            return WelcomeView(
              onNewChat: widget.onNewChat,
              onChatSelected: () {
                widget.onLoadCurrentMessages();
                setState(() {});
              },
            );
          }
          return EmptyChatView(
            projectName: context.watch<ProjectProvider>().currentProject.name,
          );
        }

        final chatWidget = Chat(
          currentUserId: widget.currentUser.id,
          chatController: widget.chatController,
          resolveUser: (id) => Future.value(
            id == widget.currentUser.id ? widget.currentUser : widget.agent,
          ),
          theme: ChatTheme.fromThemeData(theme),
          builders: Builders(
            chatAnimatedListBuilder: (context, itemBuilder) {
              return OptimizedChatList(
                scrollController: widget.scrollController,
                itemBuilder: itemBuilder,
                physics: const AlwaysScrollableScrollPhysics(),
              );
            },
            composerBuilder: (context) => const SizedBox.shrink(),
            textMessageBuilder: (
              context,
              message,
              index, {
              required isSentByMe,
              groupStatus,
            }) {
              final isStreamingMessage =
                  message.id == widget.streamingMessageId;
              final isPendingAudioMessage =
                  message.id == chatProvider.pendingAudioMessageId;

              Widget buildMessageContent({
                required BuildContext context,
                required ThemeData theme,
                required bool isSentByMe,
                required String? reasoningText,
                required String displayText,
                required bool isStreaming,
                required String messageId,
                List<ToolCallStatus> toolCallStatuses = const [],
                List<domain.DocumentChange> documentChanges = const [],
                List<ThinkingStep> thinkingSteps = const [],
                bool isIncomplete = false,
                int completionTokens = 0,
                List<MediaAttachment> media = const [],
              }) {
                final baseTextStyle = TextStyle(
                  color: isSentByMe
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurface,
                  fontSize: 15.0,
                );

                Widget contentWidget;
                if (isSentByMe) {
                  contentWidget = SelectableText(
                    displayText,
                    style: baseTextStyle,
                  );
                } else {
                  final markdownStyle = MarkdownStyleBuilder.build(
                    theme,
                    variant: MarkdownStyleVariant.chat,
                  );
                  contentWidget = MarkdownBody(
                    data: displayText,
                    styleSheet: markdownStyle,
                    selectable: true,
                  );
                }

                Widget buildMediaWidget() {
                  final images = media.where((m) => m.type == 'image').toList();
                  if (images.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: isSentByMe
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      for (final img in images)
                        if (img.bytes != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: GestureDetector(
                              onTap: () {
                                _showImagePreview(context, img.bytes!);
                              },
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  img.bytes!,
                                  width: 200,
                                  height: 200,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const Icon(Icons.broken_image, size: 48),
                                ),
                              ),
                            ),
                          ),
                    ],
                  );
                }

                return Container(
                  margin: const EdgeInsets.symmetric(vertical: 2.0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 10.0,
                  ),
                  decoration: BoxDecoration(
                    color: isSentByMe
                        ? theme.colorScheme.primary
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(20.0),
                      topRight: const Radius.circular(20.0),
                      bottomLeft: Radius.circular(isSentByMe ? 20.0 : 4.0),
                      bottomRight: Radius.circular(isSentByMe ? 4.0 : 20.0),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ThinkingPanel(
                        steps: thinkingSteps,
                        isStreaming: isStreaming,
                        messageId: messageId,
                        onOptionSelected: widget.onOptionSelected,
                      ),
                      buildMediaWidget(),
                      contentWidget,
                      if (!isStreaming && documentChanges.isNotEmpty)
                        DocumentChangesPanel(documentChanges: documentChanges),
                      if (isIncomplete && !isStreaming)
                        Text(
                          '（回复被中断）',
                          style: TextStyle(
                            fontSize: 12.0,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.5),
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      if (thinkingSteps.isNotEmpty)
                        ThinkingPanelOptions(
                          steps: thinkingSteps,
                          isStreaming: isStreaming,
                          onOptionSelected: widget.onOptionSelected,
                        ),
                      if (!isSentByMe && !isStreaming && displayText.isNotEmpty)
                        _AssistantMessageActions(
                          text: displayText,
                          projectId: context
                              .watch<ProjectProvider>()
                              .currentProject
                              .id,
                          completionTokens: completionTokens,
                        ),
                    ],
                  ),
                );
              }

              if (isStreamingMessage) {
                return Consumer<ChatProvider>(
                  builder: (context, provider, _) {
                    final reasoningText =
                        provider.currentStreamingReasoning.isNotEmpty
                            ? provider.currentStreamingReasoning
                            : null;
                    final toolCallStatuses = provider.toolCallStatuses;
                    final docChanges = provider.documentChanges;
                    final thinkingSteps = provider.thinkingSteps;
                    final hasStreamingStep = thinkingSteps
                        .any((s) => s is ReasoningStep && s.isStreaming);
                    final hasRunningTool = toolCallStatuses.any(
                      (s) => s.phase == ToolCallPhase.running,
                    );
                    final displayText = provider.fullStreamingContent;

                    return buildMessageContent(
                      context: context,
                      theme: theme,
                      isSentByMe: isSentByMe,
                      reasoningText: reasoningText,
                      displayText: displayText,
                      isStreaming: true,
                      messageId: message.id,
                      toolCallStatuses: toolCallStatuses,
                      documentChanges: docChanges,
                      thinkingSteps: thinkingSteps,
                    );
                  },
                );
              }

              if (isPendingAudioMessage) {
                final pendingDomainMsg = chatProvider.messages
                    .where((m) => m.id == message.id)
                    .firstOrNull;
                return buildMessageContent(
                  context: context,
                  theme: theme,
                  isSentByMe: isSentByMe,
                  reasoningText: null,
                  displayText: message.text,
                  isStreaming: true,
                  messageId: message.id,
                  media: pendingDomainMsg?.media ?? [],
                );
              }

              final domainMsg = chatProvider.messages
                  .where((m) => m.id == message.id)
                  .firstOrNull;

              return buildMessageContent(
                context: context,
                theme: theme,
                isSentByMe: isSentByMe,
                reasoningText: domainMsg?.reasoningContent,
                displayText: message.text,
                isStreaming: false,
                messageId: message.id,
                documentChanges: domainMsg?.documentChanges ?? [],
                thinkingSteps: domainMsg?.thinkingSteps ?? [],
                isIncomplete: domainMsg?.isIncomplete ?? false,
                completionTokens: domainMsg?.completionTokens ?? 0,
                media: domainMsg?.media ?? [],
              );
            },
          ),
        );

        return chatWidget;
      },
    );
  }
}

class _AssistantMessageActions extends StatelessWidget {
  final String text;
  final String projectId;
  final int completionTokens;
  const _AssistantMessageActions({
    required this.text,
    required this.projectId,
    this.completionTokens = 0,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Consumer<TtsProvider>(
      builder: (context, ttsProvider, _) {
        return Padding(
          padding: const EdgeInsets.only(top: 6.0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: () {
                  if (ttsProvider.isSpeaking) {
                    ttsProvider.stop();
                  } else {
                    ttsProvider.speak(text);
                  }
                },
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Icon(
                    ttsProvider.isSpeaking
                        ? Icons.stop_circle_outlined
                        : Icons.volume_up_outlined,
                    size: 14,
                    color: ttsProvider.isSpeaking
                        ? colorScheme.primary
                        : colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: text));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('已复制'),
                      duration: Duration(seconds: 1),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Icon(
                    Icons.copy_outlined,
                    size: 14,
                    color: colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: () async {
                  try {
                    await context.read<ChatProvider>().addFavorite(
                          projectId: projectId,
                          content: text,
                        );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('已收藏'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    }
                  } catch (_) {}
                },
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Icon(
                    Icons.star_outline,
                    size: 14,
                    color: colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ),
              if (completionTokens > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text(
                    formatTokens(completionTokens),
                    style: TextStyle(
                      fontSize: 10,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
