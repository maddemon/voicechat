import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../domain/models/settings.dart';
import '../providers/recording_provider.dart';
import '../providers/settings_provider.dart';

class VoiceComposer extends StatefulWidget {
  final TextEditingController textController;
  final FocusNode focusNode;
  final bool isStreaming;
  final String hintText;
  final Future<void> Function(String) onSend;
  final VoidCallback onStop;
  final Future<bool> Function() onVoiceStart;
  final Future<void> Function() onVoiceEnd;
  final ValueChanged<bool>? onMaximizeChanged;
  final bool deepThinkingEnabled;
  final ValueChanged<bool>? onDeepThinkingChanged;

  const VoiceComposer({
    super.key,
    required this.textController,
    required this.focusNode,
    required this.isStreaming,
    this.hintText = '输入消息或按住说话',
    required this.onSend,
    required this.onStop,
    required this.onVoiceStart,
    required this.onVoiceEnd,
    this.onMaximizeChanged,
    this.deepThinkingEnabled = false,
    this.onDeepThinkingChanged,
  });

  @override
  State<VoiceComposer> createState() => _VoiceComposerState();
}

class _VoiceComposerState extends State<VoiceComposer> {
  bool _searchEnabled = false;
  final int _maxLines = 5;
  final int _defaultLines = 1;
  bool _isMaximized = false;
  bool _isVoiceMode = true;
  bool _isTextFieldActive = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _activateTextField() {
    setState(() {
      _isTextFieldActive = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.focusNode.requestFocus();
    });
  }

  Future<void> _handleSubmitted(String text) async {
    if (text.trim().isNotEmpty) {
      await widget.onSend(text.trim());
      widget.textController.clear();
      setState(() {
        if (_isMaximized) {
          _isMaximized = false;
        }
        _isTextFieldActive = false;
        // 发送后切回语音模式
        _isVoiceMode = true;
      });
      widget.focusNode.unfocus();
    }
  }

  void _showPlusMenu() {
    final settingsProvider = context.read<SettingsProvider>();
    final hasSearchConfig = settingsProvider.settings.searchEngine ==
            SearchEngine.duckduckgo ||
        settingsProvider.settings.searchApiKey.isNotEmpty;

    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  Icons.language,
                  color: hasSearchConfig ? null : Colors.grey,
                ),
                title: Text(
                  '联网搜索',
                  style: TextStyle(
                    color: hasSearchConfig ? null : Colors.grey,
                  ),
                ),
                trailing: hasSearchConfig
                    ? Switch(
                        value: _searchEnabled,
                        onChanged: (value) {
                          setState(() => _searchEnabled = value);
                          Navigator.pop(context);
                        },
                      )
                    : const Icon(Icons.block, color: Colors.grey),
                onTap: hasSearchConfig
                    ? () {
                        setState(() => _searchEnabled = !_searchEnabled);
                        Navigator.pop(context);
                      }
                    : () {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('请先在设置中配置联网搜索'),
                          ),
                        );
                      },
              ),
              ListTile(
                leading: Icon(
                  Icons.psychology,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: const Text('深度思考'),
                trailing: Switch(
                  value: widget.deepThinkingEnabled,
                  onChanged: (value) {
                    widget.onDeepThinkingChanged?.call(value);
                    Navigator.pop(context);
                  },
                ),
                onTap: () {
                  widget.onDeepThinkingChanged
                      ?.call(!widget.deepThinkingEnabled);
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _toggleMaximize() {
    widget.focusNode.unfocus();
    setState(() {
      _isMaximized = !_isMaximized;
    });
    widget.onMaximizeChanged?.call(_isMaximized);
  }

  void _toggleInputMode() {
    setState(() {
      _isVoiceMode = !_isVoiceMode;
      if (_isVoiceMode) {
        _isTextFieldActive = false;
        widget.focusNode.unfocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isTextActive = !_isVoiceMode && _isTextFieldActive;

    Widget child = _buildNormalMode();

    if (!isTextActive) {
      child = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPressStart: (_) async {
          if (widget.isStreaming) return;
          await widget.onVoiceStart();
        },
        onLongPressMoveUpdate: (details) {
          final provider = context.read<RecordingProvider>();
          if (provider.isRecording) {
            provider.setCancelling(details.localOffsetFromOrigin.dy < -80.0);
          }
        },
        onLongPressEnd: (_) {
          final provider = context.read<RecordingProvider>();
          if (!provider.isRecording) return;
          if (provider.isCancelling) {
            provider.cancelRecording();
          } else {
            widget.onVoiceEnd();
          }
          provider.setCancelling(false);
        },
        child: _buildNormalMode(),
      );
    }

    return child;
  }

  Widget _buildNormalMode() {
    final recordingProvider = context.watch<RecordingProvider>();
    final isRecording = recordingProvider.isRecording;

    final theme = Theme.of(context);
    final borderColor = theme.colorScheme.outlineVariant;

    return Container(
      padding: isRecording
          ? EdgeInsets.zero
          : EdgeInsets.only(
              bottom: MediaQuery.of(context).padding.bottom,
            ).add(const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0)),
      height: isRecording ? 0 : null,
      child: Stack(
        children: [
          // 层级 1: 语音模式 - 空闲
          Opacity(
            opacity: (!isRecording && _isVoiceMode) ? 1.0 : 0.0,
            child: IgnorePointer(
              ignoring: isRecording || !_isVoiceMode,
              child: _buildVoiceButton(theme, borderColor),
            ),
          ),
          // 层级 2: 文字模式 - 空闲
          Opacity(
            opacity: (!isRecording && !_isVoiceMode) ? 1.0 : 0.0,
            child: IgnorePointer(
              ignoring: isRecording || _isVoiceMode,
              child: _isTextFieldActive
                  ? _buildTextInput(theme, borderColor)
                  : _buildTextPlaceholder(theme, borderColor),
            ),
          ),
        ],
      ),
    );
  }

  /// 语音模式按钮：左侧键盘图标 + "按住说话"文字
  Widget _buildVoiceButton(ThemeData theme, Color borderColor) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          border: Border.all(color: borderColor, width: 1),
          borderRadius: BorderRadius.circular(24),
        ),
        height: 48,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              icon: const Icon(Icons.keyboard_alt_outlined),
              onPressed: _toggleInputMode,
              tooltip: '切换到文字输入',
              padding: const EdgeInsets.all(8),
              constraints: const BoxConstraints(),
            ),
            Expanded(
              child: Text(
                '按住说话',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ),
            const SizedBox(width: 48),
            IconButton(
              icon: const Icon(Icons.add_circle_outline),
              onPressed: _showPlusMenu,
              tooltip: '更多',
              padding: const EdgeInsets.all(8),
              constraints: const BoxConstraints(),
            ),
          ],
        ),
      ),
    );
  }

  /// 文字模式：左侧麦克风图标 + 文本输入框 + 发送/Plus/展开按钮
  Widget _buildTextInput(ThemeData theme, Color borderColor) {
    final currentLines = widget.textController.text.split('\n').length.clamp(1, _maxLines);
    final showSend = widget.textController.text.isNotEmpty || widget.isStreaming;
    final showExpand = currentLines >= _maxLines || _isMaximized;

    final iconRow = Row(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (showSend)
          IconButton(
            icon: Icon(
              widget.isStreaming ? Icons.stop_circle : Icons.arrow_circle_up_outlined,
              color: widget.isStreaming ? Colors.red : theme.colorScheme.primary,
            ),
            onPressed: widget.isStreaming
                ? widget.onStop
                : () => _handleSubmitted(widget.textController.text),
            tooltip: widget.isStreaming ? '停止' : '发送',
            padding: const EdgeInsets.all(8),
            constraints: const BoxConstraints(),
          ),
        IconButton(
          icon: const Icon(Icons.add_circle_outline),
          onPressed: _showPlusMenu,
          tooltip: '更多',
          padding: const EdgeInsets.all(8),
          constraints: const BoxConstraints(),
        ),
        if (showExpand)
          IconButton(
            icon: Icon(
              _isMaximized ? Icons.close_fullscreen : Icons.open_in_full,
              size: 20,
              color: theme.colorScheme.outline,
            ),
            onPressed: _toggleMaximize,
            tooltip: _isMaximized ? '收起' : '展开',
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
          ),
      ],
    );

    if (_isMaximized) {
      return SizedBox.expand(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              border: Border.all(color: borderColor, width: 1),
              borderRadius: BorderRadius.circular(24),
            ),
            padding: const EdgeInsets.only(left: 4, right: 4, top: 8, bottom: 4),
            child: Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: TextField(
                      controller: widget.textController,
                      focusNode: widget.focusNode,
                      decoration: InputDecoration(
                        hintText: widget.hintText,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      style: theme.textTheme.bodyLarge,
                      textInputAction: TextInputAction.newline,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      keyboardType: TextInputType.multiline,
                    ),
                  ),
                ),
                iconRow,
              ],
            ),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          border: Border.all(color: borderColor, width: 1),
          borderRadius: BorderRadius.circular(24),
        ),
        padding: const EdgeInsets.only(left: 4.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Align(
              alignment: Alignment.bottomCenter,
              child: IconButton(
                icon: const Icon(Icons.mic_outlined),
                onPressed: _toggleInputMode,
                tooltip: '切换到语音输入',
                padding: const EdgeInsets.all(8),
                constraints: const BoxConstraints(),
              ),
            ),
            Expanded(
              child: _AnimatedTextField(
                textController: widget.textController,
                focusNode: widget.focusNode,
                isMaximized: _isMaximized,
                maxLines: _maxLines,
                defaultLines: _defaultLines,
                onTextChanged: () => setState(() {}),
                toggleMaximize: _toggleMaximize,
                hintText: widget.hintText,
              ),
            ),
            if (showSend)
              Align(
                alignment: Alignment.bottomCenter,
                child: IconButton(
                  icon: Icon(
                    widget.isStreaming ? Icons.stop_circle : Icons.arrow_circle_up_outlined,
                    color: widget.isStreaming
                        ? Colors.red
                        : theme.colorScheme.primary,
                  ),
                  onPressed: widget.isStreaming
                      ? widget.onStop
                      : () => _handleSubmitted(widget.textController.text),
                  tooltip: widget.isStreaming ? '停止' : '发送',
                  padding: const EdgeInsets.all(8),
                  constraints: const BoxConstraints(),
                ),
              ),
            Align(
              alignment: Alignment.bottomCenter,
              child: IconButton(
                icon: const Icon(Icons.add_circle_outline),
                onPressed: _showPlusMenu,
                tooltip: '更多',
                padding: const EdgeInsets.all(8),
                constraints: const BoxConstraints(),
              ),
            ),
            if (showExpand)
              Align(
                alignment: Alignment.bottomCenter,
                child: IconButton(
                  icon: Icon(
                    _isMaximized ? Icons.close_fullscreen : Icons.open_in_full,
                    size: 20,
                    color: theme.colorScheme.outline,
                  ),
                  onPressed: _toggleMaximize,
                  tooltip: _isMaximized ? '收起' : '展开',
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 文字模式占位区：无 TextField，点击后激活输入
  Widget _buildTextPlaceholder(ThemeData theme, Color borderColor) {
    return GestureDetector(
      onTap: _activateTextField,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            border: Border.all(color: borderColor, width: 1),
            borderRadius: BorderRadius.circular(24),
          ),
          height: 48,
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.mic_outlined),
                onPressed: _toggleInputMode,
                tooltip: '切换到语音输入',
                padding: const EdgeInsets.all(8),
                constraints: const BoxConstraints(),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    widget.hintText,
                    style: TextStyle(
                      fontSize: 15,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_outline),
                onPressed: _showPlusMenu,
                tooltip: '更多',
                padding: const EdgeInsets.all(8),
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnimatedTextField extends StatefulWidget {
  final TextEditingController textController;
  final FocusNode focusNode;
  final bool isMaximized;
  final int maxLines;
  final int defaultLines;
  final VoidCallback onTextChanged;
  final VoidCallback toggleMaximize;
  final String hintText;

  const _AnimatedTextField({
    required this.textController,
    required this.focusNode,
    required this.isMaximized,
    required this.maxLines,
    required this.defaultLines,
    required this.onTextChanged,
    required this.toggleMaximize,
    required this.hintText,
  });

  @override
  State<_AnimatedTextField> createState() => _AnimatedTextFieldState();
}

class _AnimatedTextFieldState extends State<_AnimatedTextField> {
  int _currentMaxLines = 1;

  @override
  void initState() {
    super.initState();
    widget.textController.addListener(_onTextChanged);
    widget.focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    widget.textController.removeListener(_onTextChanged);
    widget.focusNode.removeListener(_onFocusChanged);
    super.dispose();
  }

  void _onTextChanged() {
    final lines = widget.textController.text.split('\n').length;
    final newMaxLines = lines.clamp(widget.defaultLines, widget.maxLines);
    if (newMaxLines != _currentMaxLines) {
      setState(() {
        _currentMaxLines = newMaxLines;
      });
    }
    widget.onTextChanged();
  }

  void _onFocusChanged() {}

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxLines = widget.isMaximized ? null : (widget.maxLines);

    return Stack(
      children: [
        TextField(
          controller: widget.textController,
          focusNode: widget.focusNode,
          decoration: InputDecoration(
            hintText: widget.hintText,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
          style: theme.textTheme.bodyLarge,
          textInputAction: TextInputAction.newline,
          minLines: 1,
          maxLines: maxLines,
          keyboardType: TextInputType.multiline,
        ),
      ],
    );
  }
}
