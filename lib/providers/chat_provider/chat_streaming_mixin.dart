import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:voicechat_app/config/app_config.dart';

import '../../data/repositories/chat_repository.dart';
import '../../domain/models/chat.dart';
import '../../domain/models/chat_streaming_state.dart';
import '../../domain/models/message.dart';
import '../../domain/models/question_option.dart';
import '../../domain/models/thinking_step.dart';
import '../../domain/models/tool_call_status.dart';
import '../../services/llm_client.dart';
import '../chat_provider.dart' show ChatState;
import '../tts_provider.dart';

mixin ChatStreamingMixin on ChangeNotifier {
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

  Chat? get currentChat;

  ChatRepository get repository;

  TtsProvider? get ttsProvider;
  set ttsProvider(TtsProvider? value);

  int _streamingTtsSentOffset = 0;
  bool _streamingTtsEnabled = false;

  void enableStreamingTts() {
    _streamingTtsEnabled = true;
    _streamingTtsSentOffset = 0;
    ttsProvider?.resetStreamingQueue();
  }

  void disableStreamingTts() {
    _streamingTtsEnabled = false;
    _streamingTtsSentOffset = 0;
  }

  void _pushNewTextToStreamingTts(String currentContent) {
    if (!_streamingTtsEnabled) return;
    final tts = ttsProvider;
    if (tts == null) return;
    if (currentContent.length <= _streamingTtsSentOffset) return;
    final newText = currentContent.substring(_streamingTtsSentOffset);
    _streamingTtsSentOffset = currentContent.length;
    tts.enqueueStreamingText(newText);
  }

  void flushStreamingTtsRemainder() {
    final tts = ttsProvider;
    if (tts == null) return;
    if (_streamingTtsEnabled) {
      final currentContent = currentStreamingContent;
      if (currentContent.length > _streamingTtsSentOffset) {
        final remaining = currentContent.substring(_streamingTtsSentOffset);
        _streamingTtsSentOffset = currentContent.length;
        tts.enqueueStreamingText(remaining);
      }
    }
    tts.flushStreamingRemainder();
  }

  final Map<String, ChatStreamingState> _streamingStates = {};
  Map<String, ChatStreamingState> get streamingStates => _streamingStates;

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

  String? _activeStreamingChatId;
  String? get activeStreamingChatId => _activeStreamingChatId;

  bool _isBackgroundStreaming = false;
  bool get isBackgroundStreaming => _isBackgroundStreaming;

  int _contextTokens = 0;
  int _completionTokens = 0;
  int _maxContextTokens = 0;
  int? _cachedTokens;
  int _totalPromptTokens = 0;

  int get contextTokens => _contextTokens;
  int get completionTokens => _completionTokens;
  int get maxContextTokens => _maxContextTokens;
  int? get cachedTokens => _cachedTokens;
  int get totalPromptTokens => _totalPromptTokens;

  void onUsageReceived(int promptTokens, int completionTokens, int totalTokens,
      {int? cachedTokens}) {
    _contextTokens = promptTokens;
    _completionTokens += completionTokens;
    _totalPromptTokens += promptTokens;
    if (cachedTokens != null) {
      _cachedTokens = (_cachedTokens ?? 0) + cachedTokens;
    }
    if (!_isBackgroundStreaming) {
      _saveStreamingSnapshot();
      notify();
    }
  }

  void resetUsageTokens() {
    _contextTokens = 0;
    _completionTokens = 0;
    _cachedTokens = null;
    _totalPromptTokens = 0;
  }

  void setUsageTokensFromHistory({
    required int promptTokens,
    required int completionTokens,
    int? cachedTokens,
    int totalPromptTokens = 0,
  }) {
    _contextTokens = promptTokens;
    _completionTokens = completionTokens;
    _cachedTokens = cachedTokens;
    _totalPromptTokens =
        totalPromptTokens > 0 ? totalPromptTokens : promptTokens;
  }

  void setMaxContextTokens(int maxTokens) {
    final oldMax = _maxContextTokens;
    _maxContextTokens = maxTokens;
    if (oldMax > 0 && oldMax != maxTokens) {
      final oldRatio = _contextTokens / oldMax;
      _contextTokens = (_maxContextTokens * oldRatio * 0.5).toInt();
      _completionTokens = 0;
      _cachedTokens = null;
      _totalPromptTokens = 0;
    }
  }

  double get contextUsageRatio =>
      _maxContextTokens > 0 ? _contextTokens / _maxContextTokens : 0.0;

  double get cacheHitRate => _cachedTokens != null && _totalPromptTokens > 0
      ? _cachedTokens! / _totalPromptTokens
      : 0.0;

  void setContextTokensFromHistory(int tokens) {
    _contextTokens = tokens;
  }

  void freezeWithoutNotify() {
    if (_activeStreamingChatId == null) return;
    _isBackgroundStreaming = true;
    _typingTimer?.cancel();
    _flushBuffersToSnapshot();
    currentStreamingContent = '';
    currentStreamingReasoning = '';
    _accumulatedContent = '';
    _tokenBuffer.clear();
    _reasoningBuffer.clear();
    _thinkingSteps = [];
    _toolCallStatuses = [];
    _documentChanges = [];
    state = ChatState.idle;
  }

  void _saveStreamingSnapshot() {
    final chatId = _activeStreamingChatId;
    if (chatId == null) return;

    if (_isBackgroundStreaming) {
      final existing = _streamingStates[chatId];
      if (existing != null) {
        _streamingStates[chatId] = existing.copyWith(
          thinkingSteps: List.from(_thinkingSteps),
          toolCallStatuses: List.from(_toolCallStatuses),
          documentChanges: List.from(_documentChanges),
          isReasoningActive: _isReasoningActive,
          isInThinkTag: _isInThinkTag,
          contextTokens: _contextTokens,
          completionTokens: _completionTokens,
          totalPromptTokens: _totalPromptTokens,
        );
      }
      return;
    }

    _streamingStates[chatId] = ChatStreamingState(
      chatId: chatId,
      streamingContent: currentStreamingContent,
      streamingReasoning: currentStreamingReasoning,
      accumulatedContent: _accumulatedContent,
      thinkingSteps: List.from(_thinkingSteps),
      toolCallStatuses: List.from(_toolCallStatuses),
      documentChanges: List.from(_documentChanges),
      isReasoningActive: _isReasoningActive,
      isInThinkTag: _isInThinkTag,
      contextTokens: _contextTokens,
      completionTokens: _completionTokens,
      totalPromptTokens: _totalPromptTokens,
    );
  }

  void restoreStreamingState(String chatId) {
    _isBackgroundStreaming = false;
    final saved = _streamingStates[chatId];
    if (saved == null) {
      currentStreamingContent = '';
      currentStreamingReasoning = '';
      _accumulatedContent = '';
      _isReasoningActive = false;
      _isInThinkTag = false;
      _thinkingSteps = [];
      _toolCallStatuses = [];
      _documentChanges = [];
      _contextTokens = 0;
      _completionTokens = 0;
      _cachedTokens = null;
      _totalPromptTokens = 0;
      _activeStreamingChatId = null;
      return;
    }
    currentStreamingContent = saved.streamingContent;
    currentStreamingReasoning = saved.streamingReasoning;
    _accumulatedContent = saved.accumulatedContent;
    _isReasoningActive = saved.isReasoningActive;
    _isInThinkTag = saved.isInThinkTag;
    _thinkingSteps = List.from(saved.thinkingSteps);
    _toolCallStatuses = List.from(saved.toolCallStatuses);
    _documentChanges = List.from(saved.documentChanges);
    _contextTokens = saved.contextTokens;
    _completionTokens = saved.completionTokens;
    _cachedTokens = null;
    _totalPromptTokens = saved.contextTokens;
    _activeStreamingChatId = chatId;
    _tokenBuffer.clear();
    _reasoningBuffer.clear();
    if (_streamSubscription != null) {
      state = ChatState.streaming;
    }
    notify();
  }

  void removeStreamingState(String chatId) {
    _streamingStates.remove(chatId);
  }

  bool isChatStreaming(String chatId) {
    return _activeStreamingChatId == chatId && _streamSubscription != null;
  }

  bool hasChatStreamingState(String chatId) {
    return _streamingStates.containsKey(chatId);
  }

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

  void _flushBuffersToSnapshot() {
    final chatId = _activeStreamingChatId;
    if (chatId == null) {
      _tokenBuffer.clear();
      _reasoningBuffer.clear();
      return;
    }

    final saved = _streamingStates[chatId];
    String baseContent = saved?.fullStreamingContent ?? '';
    String baseReasoning = saved?.streamingReasoning ?? '';
    List<ThinkingStep> baseThinkingSteps =
        saved != null ? List.from(saved.thinkingSteps) : [];
    List<ToolCallStatus> baseToolCallStatuses =
        saved != null ? List.from(saved.toolCallStatuses) : [];
    List<DocumentChange> baseDocumentChanges =
        saved != null ? List.from(saved.documentChanges) : [];

    if (_tokenBuffer.isNotEmpty) {
      baseContent += _tokenBuffer.toString();
      _tokenBuffer.clear();
    }
    if (_reasoningBuffer.isNotEmpty) {
      baseReasoning += _reasoningBuffer.toString();
      _reasoningBuffer.clear();
      final lastStep = baseThinkingSteps.lastOrNull;
      if (lastStep is ReasoningStep) {
        baseThinkingSteps = [
          ...baseThinkingSteps.sublist(0, baseThinkingSteps.length - 1),
          ReasoningStep(text: baseReasoning, isStreaming: true),
        ];
      } else {
        baseThinkingSteps = [
          ...baseThinkingSteps,
          ReasoningStep(text: baseReasoning, isStreaming: true),
        ];
      }
    }

    if (!_isBackgroundStreaming) {
      currentStreamingContent = baseContent;
      currentStreamingReasoning = baseReasoning;
      _accumulatedContent = '';
      _thinkingSteps = baseThinkingSteps;
      _toolCallStatuses = baseToolCallStatuses;
      _documentChanges = baseDocumentChanges;
    }

    _streamingStates[chatId] = ChatStreamingState(
      chatId: chatId,
      streamingContent: baseContent,
      streamingReasoning: baseReasoning,
      accumulatedContent: '',
      thinkingSteps: baseThinkingSteps,
      toolCallStatuses: baseToolCallStatuses,
      documentChanges: baseDocumentChanges,
      isReasoningActive: _isReasoningActive,
      isInThinkTag: _isInThinkTag,
      contextTokens: _contextTokens,
      completionTokens: _completionTokens,
      totalPromptTokens: _totalPromptTokens,
    );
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
    _saveStreamingSnapshot();
    if (!_isBackgroundStreaming) {
      notify();
    }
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

  bool get _isThinkingOrToolRunning =>
      _isReasoningActive ||
      _isInThinkTag ||
      _toolCallStatuses.any((s) => s.phase == ToolCallPhase.running);

  void _startTypingAnimation() {
    if (_isBackgroundStreaming) {
      _flushBuffersToSnapshot();
      return;
    }

    if (_reasoningBuffer.isNotEmpty) {
      currentStreamingReasoning += _reasoningBuffer.toString();
      _reasoningBuffer.clear();
      _appendReasoning(currentStreamingReasoning);
      _saveStreamingSnapshot();
      notify();
      return;
    }

    if (_tokenBuffer.isNotEmpty && !_isThinkingOrToolRunning) {
      _markReasoningDone();
      if (_typingTimer?.isActive ?? false) return;
      _typingTimer = Timer.periodic(
        const Duration(milliseconds: 30),
        (timer) {
          if (_tokenBuffer.isEmpty) {
            timer.cancel();
            return;
          }

          final bufferText = _tokenBuffer.toString();
          final chunk = _takeGraphemes(bufferText, _graphemesPerTick);
          final remaining = bufferText.substring(chunk.length);
          currentStreamingContent += chunk;
          _tokenBuffer
            ..clear()
            ..write(remaining);

          _pushNewTextToStreamingTts(currentStreamingContent);
          _saveStreamingSnapshot();
          notify();
        },
      );
    }
  }

  void _flushStreamingTtsFromSnapshot(ChatStreamingState? snapshot) {
    if (!_streamingTtsEnabled) return;
    final tts = ttsProvider;
    if (tts == null) return;
    final fullContent = snapshot?.fullStreamingContent ?? '';
    if (fullContent.length > _streamingTtsSentOffset) {
      final remaining = fullContent.substring(_streamingTtsSentOffset);
      _streamingTtsSentOffset = fullContent.length;
      tts.enqueueStreamingText(remaining);
    }
    tts.flushStreamingRemainder();
  }

  ChatStreamingState? _getSnapshotForFinalize() {
    final chatId = _activeStreamingChatId;
    if (chatId == null) return null;

    if (hasBufferedContent) {
      _flushBuffersToSnapshot();
    }
    _markReasoningDone();
    if (!_isBackgroundStreaming) {
      _saveStreamingSnapshot();
    }

    return _streamingStates[chatId];
  }

  Future<void> finalizeStreaming({bool isIncomplete = false}) async {
    cancelTypingAnimation();
    final snapshot = _getSnapshotForFinalize();
    final chatId = _activeStreamingChatId;

    if (chatId == null) {
      _clearStreamingFields();
      return;
    }

    _flushStreamingTtsFromSnapshot(snapshot);

    if (snapshot != null &&
        (snapshot.fullStreamingContent.isNotEmpty ||
            snapshot.streamingReasoning.isNotEmpty)) {
      final fullContent = snapshot.streamingReasoning.isNotEmpty
          ? '${AppConfig.thinkTag}${snapshot.streamingReasoning}${AppConfig.thinkEndTag}\n\n${snapshot.fullStreamingContent}'
          : snapshot.fullStreamingContent;
      final docChanges = List<DocumentChange>.from(snapshot.documentChanges);
      final qOptions = <QuestionOption>[];
      for (final s in snapshot.toolCallStatuses) {
        if (s.toolName == 'ask_question' && s.options != null) {
          qOptions.addAll(s.options!);
        }
      }
      final tSteps = List<ThinkingStep>.from(snapshot.thinkingSteps);
      final cleanContent = snapshot.streamingReasoning.isNotEmpty
          ? snapshot.fullStreamingContent
          : fullContent;
      final reasoning = snapshot.streamingReasoning.isNotEmpty
          ? snapshot.streamingReasoning
          : null;

      final assistantMessage = await repository.saveAssistantMessage(
        chatId: chatId,
        content: fullContent,
        documentChanges: docChanges,
        questionOptions: qOptions,
        thinkingSteps: tSteps,
        isIncomplete: isIncomplete,
      );

      if (currentChat?.id == chatId) {
        messages.add(assistantMessage.copyWith(
          content: cleanContent,
          reasoningContent: reasoning,
        ));
      }
    }

    _clearStreamingFields();
    removeStreamingState(chatId);

    if (currentChat?.id == chatId) {
      state = ChatState.idle;
      notify();
    }
  }

  void _clearStreamingFields() {
    currentStreamingContent = '';
    currentStreamingReasoning = '';
    _accumulatedContent = '';
    _isReasoningActive = false;
    _tokenBuffer.clear();
    _reasoningBuffer.clear();
    _thinkingSteps = [];
    _toolCallStatuses = [];
    _documentChanges = [];
    clearDocumentChanges();
    streamSubscription = null;
    clearActiveStreamingChatId();
    setBackgroundStreaming(false);
    disableStreamingTts();
  }

  Future<void> cancelStreaming() async {
    _streamSubscription?.cancel();
    _typingTimer?.cancel();

    final chatId = _activeStreamingChatId;
    final snapshot = chatId != null ? _streamingStates[chatId] : null;
    if (chatId != null &&
        snapshot != null &&
        snapshot.fullStreamingContent.isNotEmpty) {
      await finalizeStreaming(isIncomplete: true);
      return;
    }

    _clearStreamingFields();
    if (chatId != null) {
      removeStreamingState(chatId);
    }
    state = ChatState.idle;
    notify();
  }

  void freezeCurrentStreaming() {
    if (_activeStreamingChatId == null) return;
    _isBackgroundStreaming = true;
    _typingTimer?.cancel();
    _flushBuffersToSnapshot();
    currentStreamingContent = '';
    currentStreamingReasoning = '';
    _accumulatedContent = '';
    _tokenBuffer.clear();
    _reasoningBuffer.clear();
    _thinkingSteps = [];
    _toolCallStatuses = [];
    _documentChanges = [];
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
    _isReasoningActive = true;
    _reasoningBuffer.write(token);
  }

  void clearBuffers() {
    _tokenBuffer.clear();
    _reasoningBuffer.clear();
  }

  String get fullStreamingContent => currentStreamingContent;

  void processToken(String token) => _processToken(token);
  void flushBuffers() => _flushBuffers();
  void startTypingAnimation() => _startTypingAnimation();

  void setActiveStreamingChatId(String chatId) {
    _activeStreamingChatId = chatId;
  }

  void clearActiveStreamingChatId() {
    _activeStreamingChatId = null;
  }

  void setBackgroundStreaming(bool value) {
    _isBackgroundStreaming = value;
  }

  void flushBuffersAndSaveSnapshot() {
    _flushBuffersToSnapshot();
  }

  void markAllReasoningDone() {
    _markReasoningDone();
  }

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
    _saveStreamingSnapshot();
    if (!_isBackgroundStreaming) {
      _typingTimer?.cancel();
      notify();
    }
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
    _saveStreamingSnapshot();
    if (!_isBackgroundStreaming) {
      notify();
      if (!_isThinkingOrToolRunning && _tokenBuffer.isNotEmpty) {
        _startTypingAnimation();
      }
    }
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
