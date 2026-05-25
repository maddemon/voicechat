import 'package:flutter/material.dart';

class SettingsUserAgreement extends StatelessWidget {
  const SettingsUserAgreement({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('用户协议')),
      body: const SingleChildScrollView(
        padding: EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('用户协议',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            SizedBox(height: 16),
            Text('欢迎使用 VoiceChat（以下简称"本应用"）。请仔细阅读以下协议条款。'),
            SizedBox(height: 12),
            Text('1. 服务说明',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text('本应用提供基于 AI 的语音聊天服务，包括语音识别（ASR）、语音合成（TTS）、'
                '大语言模型对话等功能。'),
            SizedBox(height: 12),
            Text('2. 用户责任',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text('用户应合法使用本应用，不得利用本应用从事违法违规活动。'
                '用户需自行负责 API Key 的安全保管。'),
            SizedBox(height: 12),
            Text('3. 隐私保护',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text('我们重视您的隐私。语音数据和对话内容仅存储在本地设备，'
                '不会上传至我们的服务器。详情请参阅隐私政策。'),
            SizedBox(height: 12),
            Text('4. 免责声明',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text('本应用按"现状"提供，不提供任何明示或暗示的保证。'
                'AI 生成的内容仅供参考，不构成专业建议。'),
            SizedBox(height: 12),
            Text('5. 协议变更',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text('我们保留随时修改本协议的权利。修改后的协议将在应用内公布，'
                '继续使用即视为接受修改。'),
          ],
        ),
      ),
    );
  }
}
