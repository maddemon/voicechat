import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:provider/provider.dart';

import '../../domain/models/message.dart' as domain;
import '../../domain/models/thinking_step.dart';
import '../../domain/models/tool_call_status.dart';
import '../../providers/chat_provider.dart';
import '../../providers/project_provider.dart';
import '../../providers/tts_provider.dart';
import '../../utils/markdown_style_builder.dart';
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
                      contentWidget,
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
                        ),
                      if (!isStreaming && documentChanges.isNotEmpty)
                        DocumentChangesPanel(documentChanges: documentChanges),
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
                return buildMessageContent(
                  context: context,
                  theme: theme,
                  isSentByMe: isSentByMe,
                  reasoningText: null,
                  displayText: message.text,
                  isStreaming: true,
                  messageId: message.id,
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
  const _AssistantMessageActions({required this.text, required this.projectId});

  @override
  Widget build(BuildContext context) {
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
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        ttsProvider.isSpeaking
                            ? Icons.stop_circle_outlined
                            : Icons.volume_up_outlined,
                        size: 14,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.5),
                      ),
                      const SizedBox(width: 2),
                      Text(
                        ttsProvider.isSpeaking ? '停止' : '朗读',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.5),
                        ),
                      ),
                    ],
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
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.copy_outlined,
                        size: 14,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.5),
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '复制',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.5),
                        ),
                      ),
                    ],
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
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.star_outline,
                        size: 14,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.5),
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '收藏',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.5),
                        ),
                      ),
                    ],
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
