import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../domain/models/message.dart' as domain;
import '../../domain/models/tool_call_status.dart';
import '../../providers/chat_provider.dart';
import '../../providers/project_provider.dart';
import '../../providers/tts_provider.dart';
import '../../widgets/empty_chat_view.dart';
import '../../widgets/project_home_view.dart';
import '../../widgets/reasoning_panel.dart';
import '../../widgets/tool_call_panel.dart';
import '../../widgets/welcome_view.dart';

/// Chat 消息列表 UI 组件
/// 提取自 chat_screen.dart 的 build() 方法
class ChatMessageList extends StatefulWidget {
  final InMemoryChatController chatController;
  final ScrollController scrollController;
  final User currentUser;
  final User agent;
  final bool isStreaming;
  final String streamingPlaceholderId;
  final VoidCallback onNewChat;
  final VoidCallback onLoadCurrentMessages;

  const ChatMessageList({
    super.key,
    required this.chatController,
    required this.scrollController,
    required this.currentUser,
    required this.agent,
    required this.isStreaming,
    required this.streamingPlaceholderId,
    required this.onNewChat,
    required this.onLoadCurrentMessages,
  });

  @override
  State<ChatMessageList> createState() => _ChatMessageListState();
}

class _ChatMessageListState extends State<ChatMessageList> {
  // 用于保存每个消息的思考面板展开状态
  final Map<String, bool> _reasoningExpandedStates = {};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Consumer<ChatProvider>(
      builder: (context, chatProvider, _) {
        if (chatProvider.state == ChatState.loading &&
            widget.chatController.messages.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        if (chatProvider.messages.isEmpty &&
            chatProvider.currentStreamingContent.isEmpty) {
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

        return Chat(
          currentUserId: widget.currentUser.id,
          chatController: widget.chatController,
          resolveUser: (id) => Future.value(
            id == widget.currentUser.id ? widget.currentUser : widget.agent,
          ),
          theme: ChatTheme.fromThemeData(theme),
          builders: Builders(
            chatAnimatedListBuilder: (context, itemBuilder) {
              return ChatAnimatedList(
                scrollController: widget.scrollController,
                itemBuilder: itemBuilder,
                insertAnimationDuration: Duration.zero,
                removeAnimationDuration: Duration.zero,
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
                  message.id == widget.streamingPlaceholderId;

              // 如果是流式消息但不在 streaming 状态，说明已经结束，不应该显示
              if (isStreamingMessage && !widget.isStreaming) {
                return const SizedBox.shrink();
              }

              // ─── 构建消息内容的内联函数 ───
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
                  final isDark = theme.brightness == Brightness.dark;
                  final codeBackground = isDark
                      ? theme.colorScheme.surfaceContainer
                      : theme.colorScheme.surfaceContainerHighest;
                  final blockquoteBorderColor = isDark
                      ? theme.colorScheme.primary.withValues(alpha: 0.5)
                      : theme.colorScheme.primary.withValues(alpha: 0.3);
                  final blockquoteBackground = isDark
                      ? theme.colorScheme.surfaceContainer
                          .withValues(alpha: 0.5)
                      : theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.5);

                  final markdownStyle =
                      MarkdownStyleSheet.fromTheme(theme).copyWith(
                    p: baseTextStyle,
                    h1: baseTextStyle.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                    h2: baseTextStyle.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                    h3: baseTextStyle.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    h4: baseTextStyle.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                    h5: baseTextStyle.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                    h6: baseTextStyle.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                    code: baseTextStyle.copyWith(
                      fontFamily: 'monospace',
                      backgroundColor: codeBackground,
                    ),
                    codeblockDecoration: BoxDecoration(
                      color: codeBackground,
                      borderRadius: BorderRadius.circular(8),
                      border: isDark
                          ? Border.all(
                              color: theme.colorScheme.outline.withValues(
                                alpha: 0.2,
                              ),
                            )
                          : null,
                    ),
                    blockquote: baseTextStyle.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.7,
                      ),
                      fontStyle: FontStyle.italic,
                    ),
                    blockquoteDecoration: BoxDecoration(
                      color: blockquoteBackground,
                      borderRadius: BorderRadius.circular(4),
                      border: Border(
                        left: BorderSide(
                          color: blockquoteBorderColor,
                          width: 3,
                        ),
                      ),
                    ),
                    listBullet: baseTextStyle,
                    a: baseTextStyle.copyWith(
                      color: theme.colorScheme.primary,
                      decoration: TextDecoration.underline,
                    ),
                    horizontalRuleDecoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: theme.dividerColor.withValues(
                            alpha: 0.5,
                          ),
                          width: 1,
                        ),
                      ),
                    ),
                    tableHead: baseTextStyle.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    tableBorder: TableBorder.all(
                      color: theme.dividerColor.withValues(alpha: 0.3),
                      width: 1,
                    ),
                    tableCellsPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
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
                      if (reasoningText != null && reasoningText.isNotEmpty)
                        ReasoningPanel(
                          reasoning: reasoningText,
                          isStreaming: isStreaming,
                          messageId: messageId,
                          // 流式消息默认展开思考面板，非流式消息保持用户的选择
                          expanded: isStreaming
                              ? true
                              : (_reasoningExpandedStates[messageId] ?? false),
                          onExpandedChanged: (expanded) {
                            setState(() {
                              _reasoningExpandedStates[messageId] = expanded;
                            });
                          },
                        ),
                      if (toolCallStatuses.isNotEmpty)
                        ToolCallPanel(statuses: toolCallStatuses),
                      contentWidget,
                      if (!isSentByMe && !isStreaming && displayText.isNotEmpty)
                        _AssistantMessageActions(text: displayText),
                      if (documentChanges.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: documentChanges.map((dc) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 4.0),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        dc.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    TextButton(
                                      onPressed: () {
                                        final projectProvider =
                                            context.read<ProjectProvider>();
                                        context.go(
                                          '/document-viewer?projectId=${Uri.encodeComponent(projectProvider.currentProject.id)}&documentId=${Uri.encodeComponent(dc.documentId)}',
                                        );
                                      },
                                      child: const Text('查看文档'),
                                    ),
                                    TextButton(
                                      onPressed: () {
                                        final projectProvider =
                                            context.read<ProjectProvider>();
                                        context.go(
                                          '/diff-viewer?projectId=${Uri.encodeComponent(projectProvider.currentProject.id)}&documentId=${Uri.encodeComponent(dc.documentId)}&displayName=${Uri.encodeComponent(dc.displayName)}&summary=${Uri.encodeComponent(dc.diffSummary)}&added=${dc.added}&removed=${dc.removed}',
                                        );
                                      },
                                      child: const Text('查看修改'),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                    ],
                  ),
                );
              }

              // ─── 流式消息：用 Consumer 实时响应 ChatProvider 变化 ───
              if (isStreamingMessage) {
                return Consumer<ChatProvider>(
                  builder: (context, provider, _) {
                    final reasoningText =
                        provider.currentStreamingReasoning.isNotEmpty
                            ? provider.currentStreamingReasoning
                            : null;
                    final displayText = provider.currentStreamingContent;
                    final toolCallStatuses = provider.toolCallStatuses;
                    final docChanges = provider.documentChanges;

                    final messageContent = buildMessageContent(
                      context: context,
                      theme: theme,
                      isSentByMe: isSentByMe,
                      reasoningText: reasoningText,
                      displayText: displayText,
                      isStreaming: true,
                      messageId: message.id,
                      toolCallStatuses: toolCallStatuses,
                      documentChanges: docChanges,
                    );

                    return messageContent;
                  },
                );
              }

              // ─── 历史消息：从 ChatProvider.messages 中获取 reasoningContent ───
              final chatProvider = context.read<ChatProvider>();
              final domainMsg = chatProvider.messages
                  .where((m) => m.id == message.id)
                  .firstOrNull;
              final reasoningText = domainMsg?.reasoningContent;
              final displayText = message.text;
              final documentChanges = domainMsg?.documentChanges ?? [];

              return buildMessageContent(
                context: context,
                theme: theme,
                isSentByMe: isSentByMe,
                reasoningText: reasoningText,
                displayText: displayText,
                isStreaming: false,
                messageId: message.id,
                documentChanges: documentChanges,
              );
            },
          ),
        );
      },
    );
  }
}

class _AssistantMessageActions extends StatelessWidget {
  final String text;
  const _AssistantMessageActions({required this.text});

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
            ],
          ),
        );
      },
    );
  }
}
