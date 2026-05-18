import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../domain/models/settings.dart';
import '../providers/recording_provider.dart';
import '../providers/settings_provider.dart';

class VoiceComposer extends StatefulWidget {
  final TextEditingController textController;
  final FocusNode focusNode;
  final bool isStreaming;
  final Future<void> Function(String) onSend;
  final VoidCallback onStop;
  final Future<void> Function() onVoiceStart;
  final Future<void> Function() onVoiceEnd;

  const VoiceComposer({
    super.key,
    required this.textController,
    required this.focusNode,
    required this.isStreaming,
    required this.onSend,
    required this.onStop,
    required this.onVoiceStart,
    required this.onVoiceEnd,
  });

  @override
  State<VoiceComposer> createState() => _VoiceComposerState();
}

class _VoiceComposerState extends State<VoiceComposer>
    with SingleTickerProviderStateMixin {
  late AnimationController _waveController;
  bool _searchEnabled = false;
  final int _maxLines = 5;
  final int _defaultLines = 1;
  bool _isMaximized = false;
  // 默认语音模式
  bool _isVoiceMode = true;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmitted(String text) async {
    if (text.trim().isNotEmpty) {
      await widget.onSend(text.trim());
      widget.textController.clear();
      setState(() {
        if (_isMaximized) {
          _isMaximized = false;
        }
        // 发送后切回语音模式
        _isVoiceMode = true;
      });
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
            ],
          ),
        );
      },
    );
  }

  void _toggleMaximize() {
    setState(() {
      _isMaximized = !_isMaximized;
    });
  }

  void _toggleInputMode() {
    setState(() {
      _isVoiceMode = !_isVoiceMode;
      if (!_isVoiceMode) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          widget.focusNode.requestFocus();
        });
      } else {
        widget.focusNode.unfocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPressStart: (_isVoiceMode && !widget.isStreaming)
          ? (_) => widget.onVoiceStart()
          : null,
      onLongPressMoveUpdate: (_isVoiceMode && !widget.isStreaming)
          ? (details) {
              final recordingProvider = context.read<RecordingProvider>();
              if (recordingProvider.isRecording) {
                final offset = details.localPosition.dy;
                recordingProvider.setCancelling(offset < -80.0);
              }
            }
          : null,
      onLongPressEnd: (_isVoiceMode && !widget.isStreaming)
          ? (_) {
              final recordingProvider = context.read<RecordingProvider>();
              if (!recordingProvider.isRecording) return;
              if (recordingProvider.isCancelling) {
                recordingProvider.cancelRecording();
              } else {
                widget.onVoiceEnd();
              }
              recordingProvider.setCancelling(false);
            }
          : null,
      child: _buildNormalMode(),
    );
  }

  Widget _buildNormalMode() {
    final recordingProvider = context.watch<RecordingProvider>();
    final isRecording = recordingProvider.isRecording;
    final isCancelling = recordingProvider.isCancelling;

    if (isRecording && !_waveController.isAnimating) {
      _waveController.repeat();
    } else if (!isRecording && _waveController.isAnimating) {
      _waveController.stop();
    }

    final theme = Theme.of(context);
    final borderColor = theme.colorScheme.outlineVariant;

    // 使用 Stack + Opacity + IgnorePointer 保持 widget 树结构稳定，
    // 避免 GestureDetector 的 child 变化导致手势识别器被重置
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).padding.bottom,
      ).add(const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0)),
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isMaximized)
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        icon: const Icon(Icons.close_fullscreen, size: 20),
                        onPressed: _toggleMaximize,
                        tooltip: '收起',
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(),
                      ),
                    ),
                  _buildTextInput(theme, borderColor),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        icon: Icon(
                          widget.isStreaming ? Icons.stop_circle : Icons.send,
                          color: widget.isStreaming
                              ? Colors.red
                              : theme.colorScheme.primary,
                        ),
                        onPressed: widget.isStreaming
                            ? widget.onStop
                            : () => _handleSubmitted(widget.textController.text),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: _showPlusMenu,
                        padding: const EdgeInsets.all(8),
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          // 层级 3: 录音中
          Opacity(
            opacity: isRecording ? 1.0 : 0.0,
            child: IgnorePointer(
              ignoring: !isRecording,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildWaveform(recordingProvider.currentAmplitude),
                  const SizedBox(height: 8),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 56,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: isCancelling
                          ? LinearGradient(colors: [
                              Colors.red.shade400,
                              Colors.red.shade700,
                            ])
                          : LinearGradient(colors: [
                              Colors.green.shade300,
                              Colors.green.shade600,
                            ]),
                    ),
                    child: Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            isCancelling ? Icons.cancel : Icons.mic,
                            color: Colors.white,
                            size: 28,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            isCancelling ? '松手取消' : '松开发送，上滑取消',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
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
            const SizedBox(width: 48), // 右侧留空保持对称
          ],
        ),
      ),
    );
  }

  /// 文字模式：左侧麦克风图标 + 文本输入框
  Widget _buildTextInput(ThemeData theme, Color borderColor) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          border: Border.all(color: borderColor, width: 1),
          borderRadius: BorderRadius.circular(24),
        ),
        padding: const EdgeInsets.only(left: 4.0, right: 8.0),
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
                onSubmitted: _handleSubmitted,
                onTextChanged: () {},
                needsMaximize: _maxLines > _defaultLines,
                toggleMaximize: _toggleMaximize,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWaveform(double amplitude) {
    const barCount = 7;
    // amplitude 是 dBFS，范围约 -160(静音) ~ 0(最大)
    // 映射到 0.0 ~ 1.0，使用典型语音范围 -50 ~ -10 dBFS 进行归一化
    final normalizedAmplitude = ((amplitude + 50) / 40).clamp(0.0, 1.0);

    return SizedBox(
      height: 32,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(barCount, (index) {
          // 相邻柱子高度有轻微差异，让波形看起来更自然
          final jitter = (index % 2 == 0) ? 1.0 : 0.75;
          final height = (4.0 + (normalizedAmplitude * 28.0 * jitter)).clamp(4.0, 32.0);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 80),
            width: 4,
            height: height,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: Colors.green.withValues(
                  alpha: 0.5 + normalizedAmplitude * 0.5),
              borderRadius: BorderRadius.circular(2),
            ),
          );
        }),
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
  final Future<void> Function(String) onSubmitted;
  final VoidCallback onTextChanged;
  final bool needsMaximize;
  final VoidCallback toggleMaximize;

  const _AnimatedTextField({
    required this.textController,
    required this.focusNode,
    required this.isMaximized,
    required this.maxLines,
    required this.defaultLines,
    required this.onSubmitted,
    required this.onTextChanged,
    required this.needsMaximize,
    required this.toggleMaximize,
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
    final maxLines = widget.isMaximized ? widget.maxLines : _currentMaxLines;

    return Stack(
      children: [
        TextField(
          controller: widget.textController,
          focusNode: widget.focusNode,
          decoration: const InputDecoration(
            hintText: '输入消息...',
            border: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
          style: theme.textTheme.bodyLarge,
          onSubmitted: (_) {},
          textInputAction: TextInputAction.newline,
          minLines: 1,
          maxLines: maxLines,
          keyboardType: TextInputType.multiline,
        ),
        if (widget.needsMaximize &&
            _currentMaxLines > widget.defaultLines &&
            !widget.isMaximized)
          Positioned(
            right: 4,
            top: 4,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: widget.toggleMaximize,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    Icons.open_in_full,
                    size: 16,
                    color: theme.colorScheme.outline,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
