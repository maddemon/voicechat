import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'providers/chat_provider.dart';
import 'providers/project_provider.dart';
import 'providers/recording_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/tts_provider.dart';
import 'providers/voice_chat_service_provider.dart';
import 'data/repositories/chat_repository.dart';
import 'data/repositories/project_repository.dart';
import 'database/daos/chat_dao.dart';
import 'database/daos/message_dao.dart';
import 'database/daos/project_dao.dart';
import 'database/database.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settingsProvider = SettingsProvider();
  await settingsProvider.loadSettings();
  runApp(VoiceChatAppProvider(settingsProvider: settingsProvider));
}

class VoiceChatAppProvider extends StatefulWidget {
  final SettingsProvider settingsProvider;

  const VoiceChatAppProvider({super.key, required this.settingsProvider});

  @override
  State<VoiceChatAppProvider> createState() => _VoiceChatAppProviderState();
}

class _VoiceChatAppProviderState extends State<VoiceChatAppProvider> {
  late final AppDatabase _database;
  late final ProjectDao _projectDao;
  late final MessageDao _messageDao;
  late final ChatDao _chatDao;
  late final ProjectRepository _projectRepository;
  late final ChatRepository _chatRepository;

  @override
  void initState() {
    super.initState();
    _database = AppDatabase();
    _projectDao = ProjectDao(_database);
    _messageDao = MessageDao(_database);
    _chatDao = ChatDao(_database);
    _projectRepository = ProjectRepository(dao: _projectDao);
    _chatRepository = ChatRepository(
      chatDao: _chatDao,
      messageDao: _messageDao,
    );
  }

  @override
  void dispose() {
    _database.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: widget.settingsProvider),
        ChangeNotifierProvider(
          create: (_) => ProjectProvider(repository: _projectRepository)..loadProjects(),
        ),
        ChangeNotifierProvider(
          create: (_) => ChatProvider(repository: _chatRepository),
        ),
        ChangeNotifierProvider(
          create: (_) => RecordingProvider(),
        ),
        ChangeNotifierProvider(
          create: (_) => TtsProvider(),
        ),
        ChangeNotifierProvider(
          create: (_) => VoiceChatServiceProvider()..init(),
        ),
      ],
      child: VoiceChatApp(),
    );
  }
}