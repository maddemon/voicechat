import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'app_scaffold.dart';
import 'providers/chat_provider.dart';
import 'providers/project_provider.dart';
import 'providers/recording_provider.dart';
import 'providers/settings_provider.dart';
import 'data/repositories/chat_repository.dart';
import 'data/repositories/project_repository.dart';
import 'database/daos/message_dao.dart';
import 'database/database.dart';
import 'screens/chat_screen.dart';
import 'screens/project_list_screen.dart';
import 'screens/settings_screen.dart';
import 'widgets/app_drawer.dart';
import 'domain/models/project.dart';

void _showCreateProjectDialog(BuildContext context) {
  final nameController = TextEditingController();
  final promptController = TextEditingController();

  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('创建 Project'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameController,
            decoration: const InputDecoration(
              labelText: '名称',
              hintText: '例如：英语口语教练',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16.0),
          TextField(
            controller: promptController,
            decoration: const InputDecoration(
              labelText: 'System Prompt（可选）',
              hintText: '你是一个英语口语教练...',
              border: OutlineInputBorder(),
            ),
            maxLines: 3,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            if (nameController.text.trim().isNotEmpty) {
              context.read<ProjectProvider>().createProject(
                CreateProjectInput(
                  name: nameController.text.trim(),
                  systemPrompt: promptController.text.trim(),
                ),
              );
              Navigator.of(context).pop();
            }
          },
          child: const Text('创建'),
        ),
      ],
    ),
  );
}

class VoiceChatApp extends StatelessWidget {
  VoiceChatApp({super.key});

  final _rootNavigatorKey = GlobalKey<NavigatorState>();
  final _shellNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'shell');

  late final GoRouter _router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/chat',
    routes: [
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) {
          Widget? fab;
          if (state.matchedLocation == '/projects') {
            fab = FloatingActionButton(
              onPressed: () => _showCreateProjectDialog(context),
              child: const Icon(Icons.add),
            );
          }
          return _AppShell(child: child, floatingActionButton: fab);
        },
        routes: [
          GoRoute(
            path: '/chat',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: ChatScreen(),
            ),
          ),
          GoRoute(
            path: '/projects',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: ProjectListScreen(),
            ),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SettingsScreen(),
            ),
          ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'VoiceChat',
      debugShowCheckedModeBanner: false,
      routerConfig: _router,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.blue,
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.blue,
        brightness: Brightness.dark,
      ),
    );
  }
}

class _AppShell extends StatelessWidget {
  final Widget child;
  final Widget? floatingActionButton;

  const _AppShell({required this.child, this.floatingActionButton});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: scaffoldKey,
      drawer: const AppDrawer(),
      floatingActionButton: floatingActionButton,
      body: child,
    );
  }
}