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
  final _key = GlobalKey();
  late AnimationController _waveController;
  bool _searchEnabled = false;
  final int _maxLines = 5;
  final int _defaultLines = 1;
  bool _isMaximized = false;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(covariant VoiceComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  void _measure() {}

  Future<void> _handleSubmitted(String text) async {
    if (text.trim().isNotEmpty) {
      await widget.onSend(text.trim());
      widget.textController.clear();
      setState(() {
        if (_isMaximized) {
          _isMaximized = false;
        }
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

  @override
  Widget build(BuildContext context) {
    return _buildNormalMode();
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

    if (isRecording) {
      return Container(
        key: _key,
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).padding.bottom,
        ).add(const EdgeInsets.all(8.0)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildWaveform(recordingProvider.currentAmplitude),
            const SizedBox(height: 8),
            GestureDetector(
              onLongPressStart: (_) => widget.onVoiceStart(),
              onLongPressMoveUpdate: (details) {
                final offset = details.localPosition.dy;
                recordingProvider.setCancelling(offset < -80.0);
              },
              onLongPressEnd: (_) {
                if (recordingProvider.isCancelling) {
                  recordingProvider.cancelRecording();
                } else {
                  widget.onVoiceEnd();
                }
                recordingProvider.setCancelling(false);
              },
              child: AnimatedContainer(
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
            ),
          ],
        ),
      );
    }

    final theme = Theme.of(context);
    final borderColor = theme.colorScheme.outlineVariant;
    final backgroundColor = theme.colorScheme.surfaceContainerHighest;

    return Container(
      key: _key,
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).padding.bottom,
      ).add(const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0)),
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
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Container(
              decoration: BoxDecoration(
                color: backgroundColor,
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
                      icon: const Icon(Icons.mic),
                      onPressed: widget.onVoiceStart,
                      tooltip: '按住说话',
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
                      onTextChanged: _measure,
                      needsMaximize: _maxLines > _defaultLines,
                      toggleMaximize: _toggleMaximize,
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: IconButton(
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
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: _showPlusMenu,
                      padding: const EdgeInsets.all(8),
                      constraints: const BoxConstraints(),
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

  Widget _buildWaveform(double amplitude) {
    const barCount = 7;
    final normalizedAmplitude = (amplitude / 1000).clamp(0.0, 1.0);

    return SizedBox(
      height: 32,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(barCount, (index) {
          final height = 4.0 + (normalizedAmplitude * 28.0);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 80),
            width: 4,
            height: height,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color:
                  Colors.green.withValues(alpha: 0.7 + normalizedAmplitude * 0.3),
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
            hintText: '按住说话或点击输入',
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
