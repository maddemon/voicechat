import 'package:flutter/material.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:provider/provider.dart';

import '../providers/recording_provider.dart';
import '../providers/settings_provider.dart';
import '../domain/models/settings.dart';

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

  void _measure() {
    if (!mounted) return;
    final renderBox = _key.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox != null) {
      final height = renderBox.size.height;
      final bottomSafeArea = MediaQuery.of(context).padding.bottom;
      context
          .read<ComposerHeightNotifier?>()
          ?.setHeight(height - bottomSafeArea);
    }
  }

  Future<void> _handleSubmitted(String text) async {
    if (text.trim().isNotEmpty) {
      await widget.onSend(text.trim());
      widget.textController.clear();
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
                            content:
                                Text('请先在设置中配置联网搜索'),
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

    return Container(
      key: _key,
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).padding.bottom,
      ).add(const EdgeInsets.all(8.0)),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.mic),
            onPressed: widget.onVoiceStart,
            tooltip: '按住说话',
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  width: 1.0,
                ),
              ),
              child: GestureDetector(
                onLongPressStart: (_) {
                  widget.onVoiceStart();
                },
                onLongPressEnd: (_) {
                  widget.onVoiceEnd();
                },
                child: TextField(
                  controller: widget.textController,
                  focusNode: widget.focusNode,
                  decoration: const InputDecoration(
                    hintText: '按住说话或点击输入',
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  style: Theme.of(context).textTheme.bodyLarge,
                  onSubmitted: _handleSubmitted,
                  textInputAction: TextInputAction.send,
                  minLines: 1,
                  maxLines: 1,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            icon: Icon(
              widget.isStreaming ? Icons.stop_circle : Icons.send,
              color: widget.isStreaming
                  ? Colors.red
                  : Theme.of(context).colorScheme.primary,
            ),
            onPressed: widget.isStreaming
                ? widget.onStop
                : () => _handleSubmitted(widget.textController.text),
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            onPressed: _showPlusMenu,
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
              color: Colors.green.withValues(alpha: 0.7 + normalizedAmplitude * 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          );
        }),
      ),
    );
  }
}