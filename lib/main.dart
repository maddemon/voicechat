import 'package:flutter/material.dart';
import 'injection.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 初始化依赖注入
  await configureDependencies();
  
  runApp(const VoiceChatAppWithProviders());
}

class VoiceChatAppWithProviders extends StatelessWidget {
  const VoiceChatAppWithProviders({super.key});

  @override
  Widget build(BuildContext context) {
    return InjectedProviders(
      child: VoiceChatApp(),
    );
  }
}