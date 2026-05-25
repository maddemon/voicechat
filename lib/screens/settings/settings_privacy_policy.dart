import 'package:flutter/material.dart';

class SettingsPrivacyPolicy extends StatelessWidget {
  const SettingsPrivacyPolicy({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('隐私政策')),
      body: const SingleChildScrollView(
        padding: EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('隐私政策',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            SizedBox(height: 16),
            Text('VoiceChat（以下简称"本应用"）尊重并保护您的隐私。本政策说明我们如何收集、使用和保护您的信息。'),
            SizedBox(height: 12),
            Text('1. 信息收集',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text('本应用收集以下信息：'),
            Text('• 语音录音数据：用于实时语音识别（ASR），处理后在本地删除'),
            Text('• API Key：您输入的大模型、搜索等服务的密钥，仅存储在本地'),
            Text('• 对话历史：存储在本地设备，用于提供对话上下文'),
            SizedBox(height: 12),
            Text('2. 信息使用',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text('所有数据仅在本地设备处理，不会上传至我们的服务器。'
                '语音数据在完成识别后立即丢弃。API Key 仅用于向您指定的第三方服务发起请求。'),
            SizedBox(height: 12),
            Text('3. 第三方服务',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text('本应用会向您配置的第三方服务（如 DeepSeek API、OpenAI API 等）发送数据。'
                '这些服务的数据处理受其各自的隐私政策约束。'),
            SizedBox(height: 12),
            Text('4. 数据安全',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text('我们采用行业标准的安全措施保护您的数据。所有数据存储在本地设备的加密存储中。'),
            SizedBox(height: 12),
            Text('5. 您的权利',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text('您可以随时在应用设置中查看、编辑或删除所有本地数据。'
                '卸载应用将清除所有本地存储的数据。'),
            SizedBox(height: 12),
            Text('6. 政策更新',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text('我们可能会更新本隐私政策。更新后的政策将在应用内公布。'),
          ],
        ),
      ),
    );
  }
}
