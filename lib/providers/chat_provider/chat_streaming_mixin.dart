import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:voicechat_app/config/app_config.dart';

import '../../domain/models/message.dart';
import '../../domain/models/question_option.dart';
import '../../domain/models/thinking_step.dart';
import '../../domain/models/tool_call_status.dart';
import '../../services/llm_client.dart';
import '../chat_provider.dart' show ChatState;

/// ChatProvider 的流式消息处理模块
mixin ChatStreamingMixin on ChangeNotifier {
  // 由使用此 mixin 的类提供这些字段和方法
  List<ChatMessage> get messages;
  set messages(List<ChatMessage> value);

  ChatState get state;
  set state(ChatState value);

  String get currentStreamingContent;
  set currentStreamingContent(String value);

  String get currentStreamingReasoning;
  set currentStreamingReasoning(String value);

  String get errorMessage;
  set errorMessage(String value);

  String get lastGeneratedTitle;
  set lastGeneratedTitle(String value);

  void notify();

  List<ToolCallStatus> _toolCallStatuses = [];
  List<ToolCallStatus> get toolCallStatuses => _toolCallStatuses;

  List<ThinkingStep> _thinkingSteps = [];
  List<ThinkingStep> get thinkingSteps => _thinkingSteps;

  void clearThinkingSteps() {
    _thinkingSteps = [];
  }

  void clearToolCallStatuses() {
    _toolCallStatuses = [];
  }

  List<DocumentChange> _documentChanges = [];
  List<DocumentChange> get documentChanges => _documentChanges;

  void clearDocumentChanges() {
    _documentChanges = [];
  }

  StreamSubscription<dynamic>? _streamSubscription;
  Timer? _typingTimer;
  final StringBuffer _tokenBuffer = StringBuffer();
  final StringBuffer _reasoningBuffer = StringBuffer();
  bool _isInThinkTag = false;

  void _processToken(String token) {
    if (token.isEmpty) return;

    var remaining = _cleanInvalidUtf16(token);

    while (remaining.isNotEmpty) {
      if (!_isInThinkTag) {
        final thinkStart = remaining.indexOf(AppConfig.thinkTag);
        if (thinkStart == -1) {
          _tokenBuffer.write(remaining);
          remaining = '';
        } else {
          if (thinkStart > 0) {
            _tokenBuffer.write(remaining.substring(0, thinkStart));
          }
          remaining = remaining.substring(thinkStart + 7);
          _isInThinkTag = true;
        }
      } else {
        final thinkEnd = remaining.indexOf(AppConfig.thinkEndTag);
        if (thinkEnd == -1) {
          _reasoningBuffer.write(remaining);
          remaining = '';
        } else {
          _reasoningBuffer.write(remaining.substring(0, thinkEnd));
          remaining = remaining.substring(thinkEnd + 8);
          _isInThinkTag = false;
        }
      }
    }
  }

  String _cleanInvalidUtf16(String input) {
    try {
      return input.replaceAll(
        RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'),
        '',
      );
    } catch (_) {
      return input;
    }
  }

  void _flushBuffers() {
    if (_tokenBuffer.isNotEmpty) {
      currentStreamingContent += _tokenBuffer.toString();
      _tokenBuffer.clear();
    }
    if (_reasoningBuffer.isNotEmpty) {
      currentStreamingReasoning += _reasoningBuffer.toString();
      _reasoningBuffer.clear();
      _appendReasoning(currentStreamingReasoning);
    }
    notify();
  }

  void _appendReasoning(String text) {
    final lastStep = _thinkingSteps.lastOrNull;
    if (lastStep is ReasoningStep) {
      _thinkingSteps = [
        ..._thinkingSteps.sublist(0, _thinkingSteps.length - 1),
        ReasoningStep(text: text, isStreaming: true),
      ];
    } else {
      _thinkingSteps = [
        ..._thinkingSteps,
        ReasoningStep(text: text, isStreaming: true),
      ];
    }
  }

  String _takeFirstGrapheme(String text) {
    if (text.isEmpty) return '';
    final runes = text.runes;
    if (runes.isEmpty) return '';
    final firstRune = runes.first;
    final char = String.fromCharCode(firstRune);
    if (text.startsWith(char)) return char;
    return text.substring(0, 1);
  }

  void _startTypingAnimation() {
    if (_typingTimer?.isActive ?? false) return;

    _typingTimer = Timer.periodic(
      const Duration(milliseconds: 30),
      (timer) {
        final hasContent = _tokenBuffer.isNotEmpty;
        final hasReasoning = _reasoningBuffer.isNotEmpty;

        if (!hasContent && !hasReasoning) {
          timer.cancel();
          return;
        }

        // 严格串行策略：必须等思考内容完全显示后，才开始显示回答
        // 1. 只要思考缓冲区还有数据，就继续输出思考
        // 2. 只有当思考缓冲区完全清空后，才开始处理正文缓冲区
        if (hasReasoning) {
          final bufferText = _reasoningBuffer.toString();
          final char = _takeFirstGrapheme(bufferText);
          final remaining = bufferText.substring(char.length);
          currentStreamingReasoning += char;
          _reasoningBuffer
            ..clear()
            ..write(remaining);
          _appendReasoning(currentStreamingReasoning);
        } else if (hasContent && _reasoningBuffer.length == 0) {
          // 回答阶段：只有思考缓冲区完全清空后，才逐字输出 content
          // 注意：必须检查 _reasoningBuffer.length == 0，而不是 _isInThinkTag
          // 因为 _isInThinkTag 可能在 </think> 出现时就被设为 false，
          // 但 _reasoningBuffer 可能还有剩余字符没显示完
          final bufferText = _tokenBuffer.toString();
          final char = _takeFirstGrapheme(bufferText);
          final remaining = bufferText.substring(char.length);
          currentStreamingContent += char;
          _tokenBuffer
            ..clear()
            ..write(remaining);
        }

        notify();
      },
    );
  }

  void cancelStreaming() {
    _streamSubscription?.cancel();
    _streamSubscription = null;
    _typingTimer?.cancel();
    _tokenBuffer.clear();
    _reasoningBuffer.clear();
    currentStreamingContent = '';
    currentStreamingReasoning = '';
    _toolCallStatuses = [];
    _thinkingSteps = [];
    state = ChatState.idle;
    notify();
  }

  bool get isStreamActive => _streamSubscription != null;

  void disposeStreaming() {
    _streamSubscription?.cancel();
    _typingTimer?.cancel();
  }

  // 暴露给外部使用的方法
  StreamSubscription<dynamic>? get streamSubscription => _streamSubscription;
  set streamSubscription(StreamSubscription<dynamic>? value) {
    _streamSubscription = value;
  }

  Timer? get typingTimer => _typingTimer;
  set typingTimer(Timer? value) {
    _typingTimer = value;
  }

  StringBuffer get tokenBuffer => _tokenBuffer;
  StringBuffer get reasoningBuffer => _reasoningBuffer;
  bool get isInThinkTag => _isInThinkTag;
  set isInThinkTag(bool value) {
    _isInThinkTag = value;
  }

  // 公开方法供外部调用
  void processToken(String token) => _processToken(token);
  void flushBuffers() => _flushBuffers();
  void startTypingAnimation() => _startTypingAnimation();

  void onToolCallsStarted(List<CompletedToolCall> toolCalls) {
    _toolCallStatuses = toolCalls
        .map((tc) => ToolCallStatus(
              toolCallId: tc.id,
              toolName: tc.name,
              displayName: ToolCallStatus.displayNames[tc.name] ?? tc.name,
              phase: ToolCallPhase.running,
              startTime: DateTime.now(),
            ))
        .toList();

    final lastStep = _thinkingSteps.lastOrNull;
    if (lastStep is ReasoningStep && lastStep.isStreaming) {
      _thinkingSteps = [
        ..._thinkingSteps.sublist(0, _thinkingSteps.length - 1),
        ReasoningStep(text: lastStep.text, isStreaming: false),
      ];
    }
    for (final tc in toolCalls) {
      _thinkingSteps = [
        ..._thinkingSteps,
        ToolCallStep(
          status: ToolCallStatus(
            toolCallId: tc.id,
            toolName: tc.name,
            displayName: ToolCallStatus.displayNames[tc.name] ?? tc.name,
            phase: ToolCallPhase.running,
            startTime: DateTime.now(),
          ),
        ),
      ];
    }
    notify();
  }

  void onToolCallCompleted(String toolCallId, String summary,
      {String? detail,
      DocumentChange? documentChange,
      String? questionText,
      List<QuestionOption>? options}) {
    _toolCallStatuses = _toolCallStatuses
        .map((s) => s.toolCallId == toolCallId
            ? s.copyWith(
                phase: ToolCallPhase.done,
                summary: summary,
                detail: detail,
                elapsed: DateTime.now().difference(s.startTime),
                questionText: questionText,
                options: options,
              )
            : s)
        .toList();

    _thinkingSteps = _thinkingSteps.map((step) {
      if (step is ToolCallStep && step.status.toolCallId == toolCallId) {
        return ToolCallStep(
          status: step.status.copyWith(
            phase: ToolCallPhase.done,
            summary: summary,
            detail: detail,
            elapsed: DateTime.now().difference(step.status.startTime),
            questionText: questionText,
            options: options,
          ),
        );
      }
      return step;
    }).toList();

    if (documentChange != null) {
      _documentChanges.add(documentChange);
    }
    notify();
  }

  List<QuestionOption> questionOptionsFromStatuses() {
    for (final s in _toolCallStatuses) {
      if (s.toolName == 'ask_question' && s.options != null) {
        return s.options!;
      }
    }
    return [];
  }
}
