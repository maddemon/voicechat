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
  final int contextTokens;
  final int completionTokens;
  final int totalPromptTokens;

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
    this.contextTokens = 0,
    this.completionTokens = 0,
    this.totalPromptTokens = 0,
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
    int? contextTokens,
    int? completionTokens,
    int? totalPromptTokens,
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
      contextTokens: contextTokens ?? this.contextTokens,
      completionTokens: completionTokens ?? this.completionTokens,
      totalPromptTokens: totalPromptTokens ?? this.totalPromptTokens,
    );
  }

  bool get isActive =>
      streamingContent.isNotEmpty ||
      streamingReasoning.isNotEmpty ||
      accumulatedContent.isNotEmpty;

  String get fullStreamingContent => accumulatedContent + streamingContent;
}
