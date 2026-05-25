import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';
import '../../providers/tts_provider.dart';
import '../../utils/auto_save_mixin.dart';
import '../../widgets/slider_config_card.dart';
import '../settings/asr_config_card.dart';
import '../settings/tts_config_card.dart';

class SettingsVoiceScreen extends StatefulWidget {
  const SettingsVoiceScreen({super.key});

  @override
  State<SettingsVoiceScreen> createState() => _SettingsVoiceScreenState();
}

class _SettingsVoiceScreenState extends State<SettingsVoiceScreen>
    with AutoSaveMixin<SettingsVoiceScreen> {
  double _ttsSpeed = 1.0;
  int _interruptDelayMs = 1000;
  double _audioDetectionThreshold = 0.5;
  int _maxRecordingDurationMs = 60000;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>().settings;
    _ttsSpeed = settings.ttsSpeed;
    _interruptDelayMs = settings.interruptDelayMs;
    _audioDetectionThreshold = settings.audioDetectionThreshold;
    _maxRecordingDurationMs = settings.maxRecordingDurationMs;
  }

  @override
  Future<void> doSave() async {
    final settingsProvider = context.read<SettingsProvider>();
    final ttsProvider = context.read<TtsProvider>();
    final previousSpeed = settingsProvider.settings.ttsSpeed;
    await settingsProvider.updateSettings(
      settingsProvider.settings.copyWith(
        ttsSpeed: _ttsSpeed,
        interruptDelayMs: _interruptDelayMs,
        audioDetectionThreshold: _audioDetectionThreshold,
        maxRecordingDurationMs: _maxRecordingDurationMs,
      ),
    );
    if (_ttsSpeed != previousSpeed) {
      await ttsProvider.setSpeed(_ttsSpeed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('语音交互')),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          AsrConfigCard(onScheduleSave: () => scheduleAutoSave()),
          const SizedBox(height: 16),
          TtsConfigCard(
            ttsSpeed: _ttsSpeed,
            onTtsSpeedChanged: (value) => setState(() => _ttsSpeed = value),
            onScheduleSave: () => scheduleAutoSave(),
          ),
          const SizedBox(height: 16),
          SliderConfigCard(
            icon: Icons.timer,
            title: '打断延迟',
            description: '检测到用户说话后延迟开始打断的时间，范围 100~1000ms',
            value: _interruptDelayMs.toDouble(),
            min: 100,
            max: 1000,
            divisions: 9,
            labelBuilder: (v) => '${v.toInt()}ms',
            displayValueBuilder: (v) => '${v.toInt()}ms',
            onChanged: (value) {
              setState(() => _interruptDelayMs = value.toInt());
              scheduleAutoSave();
            },
          ),
          const SizedBox(height: 16),
          SliderConfigCard(
            icon: Icons.graphic_eq,
            title: '音频检测阈值',
            description: '音频信号检测灵敏度，值越小越容易检测到声音',
            value: _audioDetectionThreshold,
            min: 0.0,
            max: 1.0,
            divisions: 10,
            labelBuilder: (v) => v.toStringAsFixed(2),
            displayValueBuilder: (v) => v.toStringAsFixed(2),
            onChanged: (value) {
              setState(() => _audioDetectionThreshold = value);
              scheduleAutoSave();
            },
          ),
          const SizedBox(height: 16),
          SliderConfigCard(
            icon: Icons.mic,
            title: '最大录音时长',
            description: '单次录音的最大持续时间，范围 10~120 秒',
            value: _maxRecordingDurationMs.toDouble(),
            min: 10000,
            max: 120000,
            divisions: 11,
            labelBuilder: (v) => '${(v.toInt() ~/ 1000)}秒',
            displayValueBuilder: (v) => '${(v.toInt() ~/ 1000)}秒',
            onChanged: (value) {
              setState(() => _maxRecordingDurationMs = value.toInt());
              scheduleAutoSave();
            },
          ),
          const SizedBox(height: 16),
          Card(
            child: Consumer<SettingsProvider>(
              builder: (context, provider, _) {
                return SwitchListTile(
                  title: const Text('声音提示'),
                  subtitle: const Text('发送语音时播放提示音'),
                  value: provider.settings.soundAlertEnabled,
                  onChanged: (value) async {
                    await provider.updateSoundAlertEnabled(value);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
