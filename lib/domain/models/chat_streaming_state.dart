import 'thinking_step.dart';
import 'tool_call_status.dart';
import 'message.dart';

class ChatStreamingState {
  final String chatId;
  final String streamingContent;
  final String streamingReasoning;
  final String accumulatedContent;
  final List<ThinkingStep> thinkingSteps;
  final List<ToolCallStatus> toolCallStatuses;
  final List<DocumentChange> documentChanges;
  final bool isReasoningActive;
  final bool isInThinkTag;

  const ChatStreamingState({
    required this.chatId,
    this.streamingContent = '',
    this.streamingReasoning = '',
    this.accumulatedContent = '',
    this.thinkingSteps = const [],
    this.toolCallStatuses = const [],
    this.documentChanges = const [],
    this.isReasoningActive = false,
    this.isInThinkTag = false,
  });

  ChatStreamingState copyWith({
    String? streamingContent,
    String? streamingReasoning,
    String? accumulatedContent,
    List<ThinkingStep>? thinkingSteps,
    List<ToolCallStatus>? toolCallStatuses,
    List<DocumentChange>? documentChanges,
    bool? isReasoningActive,
    bool? isInThinkTag,
  }) {
    return ChatStreamingState(
      chatId: chatId,
      streamingContent: streamingContent ?? this.streamingContent,
      streamingReasoning: streamingReasoning ?? this.streamingReasoning,
      accumulatedContent: accumulatedContent ?? this.accumulatedContent,
      thinkingSteps: thinkingSteps ?? this.thinkingSteps,
      toolCallStatuses: toolCallStatuses ?? this.toolCallStatuses,
      documentChanges: documentChanges ?? this.documentChanges,
      isReasoningActive: isReasoningActive ?? this.isReasoningActive,
      isInThinkTag: isInThinkTag ?? this.isInThinkTag,
    );
  }

  bool get isActive =>
      streamingContent.isNotEmpty ||
      streamingReasoning.isNotEmpty ||
      accumulatedContent.isNotEmpty;

  String get fullStreamingContent => accumulatedContent + streamingContent;
}
