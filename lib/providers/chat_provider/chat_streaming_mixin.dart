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
  String _accumulatedContent = '';
  bool _isInThinkTag = false;
  bool _isReasoningActive = false;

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
    _markReasoningDone();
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

  void _markReasoningDone() {
    final lastStep = _thinkingSteps.lastOrNull;
    if (lastStep is ReasoningStep && lastStep.isStreaming) {
      _thinkingSteps = [
        ..._thinkingSteps.sublist(0, _thinkingSteps.length - 1),
        ReasoningStep(text: lastStep.text, isStreaming: false),
      ];
    }
  }

  String _takeGraphemes(String text, int count) {
    if (text.isEmpty || count <= 0) return '';
    var taken = 0;
    var offset = 0;
    final runes = text.runes;
    for (final rune in runes) {
      final char = String.fromCharCode(rune);
      final charLen = text.startsWith(char, offset) ? char.length : 1;
      offset += charLen;
      taken++;
      if (taken >= count) break;
    }
    return text.substring(0, offset);
  }

  static const int _graphemesPerTick = 1;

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

        if (hasReasoning) {
          final bufferText = _reasoningBuffer.toString();
          final chunk = _takeGraphemes(bufferText, _graphemesPerTick);
          final remaining = bufferText.substring(chunk.length);
          currentStreamingReasoning += chunk;
          _reasoningBuffer
            ..clear()
            ..write(remaining);
          _appendReasoning(currentStreamingReasoning);
        } else if (hasContent && _reasoningBuffer.isEmpty && !_isReasoningActive) {
          _markReasoningDone();
          final bufferText = _tokenBuffer.toString();
          final chunk = _takeGraphemes(bufferText, _graphemesPerTick);
          final remaining = bufferText.substring(chunk.length);
          currentStreamingContent += chunk;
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
    _accumulatedContent = '';
    _isReasoningActive = false;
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

  StreamSubscription<dynamic>? get streamSubscription => _streamSubscription;
  set streamSubscription(StreamSubscription<dynamic>? value) {
    _streamSubscription = value;
  }

  bool get hasBufferedContent =>
      _tokenBuffer.isNotEmpty || _reasoningBuffer.isNotEmpty;

  void cancelTypingAnimation() {
    _typingTimer?.cancel();
  }

  void resetThinkTag() {
    _isInThinkTag = false;
    _accumulatedContent = '';
    _isReasoningActive = false;
  }

  void writeTokenToBuffer(String token) {
    _tokenBuffer.write(token);
    _isReasoningActive = false;
  }

  void writeReasoningToBuffer(String token) {
    if (!_isReasoningActive && currentStreamingContent.isNotEmpty) {
      _accumulatedContent += currentStreamingContent;
      currentStreamingContent = '';
    }
    _isReasoningActive = true;
    _reasoningBuffer.write(token);
  }

  void clearBuffers() {
    _tokenBuffer.clear();
    _reasoningBuffer.clear();
  }

  String get fullStreamingContent => _accumulatedContent + currentStreamingContent;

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
