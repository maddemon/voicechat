import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'app_scaffold.dart';
import 'data/repositories/chat_repository.dart';
import 'data/repositories/project_repository.dart';
import 'domain/models/project.dart';
import 'injection.dart';
import 'providers/chat_provider.dart';
import 'providers/navigation_stack_provider.dart';
import 'providers/project_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/sound_alert_provider.dart';
import 'providers/voice_chat_orchestrator.dart';
import 'providers/voice_chat_service_provider.dart';
import 'screens/chat_list_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/create_project_screen.dart';
import 'screens/diff_viewer_screen.dart';
import 'screens/document_viewer_screen.dart';
import 'screens/project_list_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/settings/settings_llm_screen.dart';
import 'screens/settings/settings_voice_screen.dart';
import 'screens/settings/settings_search_screen.dart';
import 'screens/settings/settings_about_screen.dart';
import 'screens/settings/settings_privacy_screen.dart';
import 'screens/settings/settings_user_agreement.dart';
import 'screens/settings/settings_privacy_policy.dart';
import 'screens/favorites_screen.dart';
import 'screens/memory_list_screen.dart';
import 'services/memory_service.dart';
import 'services/resource_decompress_service.dart';
import 'widgets/app_sidebar.dart';
import 'widgets/dual_sidebar_scaffold.dart';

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
              onPressed: () => context.go('/projects/new'),
              child: const Icon(Icons.add),
            );
          }
          return _AppShell(floatingActionButton: fab, child: child);
        },
        routes: [
          GoRoute(
            path: '/chat',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: ChatScreen(),
            ),
          ),
          GoRoute(
            path: '/chats',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: ChatListScreen(),
            ),
          ),
          GoRoute(
            path: '/projects',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: ProjectListScreen(),
            ),
          ),
          GoRoute(
            path: '/projects/new',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: CreateProjectScreen(),
            ),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SettingsScreen(),
            ),
          ),
          GoRoute(
            path: '/settings/llm',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SettingsLlmScreen(),
            ),
          ),
          GoRoute(
            path: '/settings/voice',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SettingsVoiceScreen(),
            ),
          ),
          GoRoute(
            path: '/settings/search',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SettingsSearchScreen(),
            ),
          ),
          GoRoute(
            path: '/settings/favorites',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: FavoritesScreen(),
            ),
          ),
          GoRoute(
            path: '/settings/memory',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: MemoryListScreen(),
            ),
          ),
          GoRoute(
            path: '/settings/privacy',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SettingsPrivacyScreen(),
            ),
          ),
          GoRoute(
            path: '/settings/about',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SettingsAboutScreen(),
            ),
          ),
          GoRoute(
            path: '/settings/about/user-agreement',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SettingsUserAgreement(),
            ),
          ),
          GoRoute(
            path: '/settings/about/privacy-policy',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SettingsPrivacyPolicy(),
            ),
          ),
          GoRoute(
            path: '/search',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SearchScreen(),
            ),
          ),
          GoRoute(
            path: '/document-viewer',
            pageBuilder: (context, state) {
              final documentId = state.uri.queryParameters['documentId'] ?? '';
              final projectId = state.uri.queryParameters['projectId'] ?? '';
              return NoTransitionPage(
                child: DocumentViewerScreen(
                  projectId: projectId,
                  documentId: documentId,
                ),
              );
            },
          ),
          GoRoute(
            path: '/diff-viewer',
            pageBuilder: (context, state) {
              final documentId = state.uri.queryParameters['documentId'] ?? '';
              final projectId = state.uri.queryParameters['projectId'] ?? '';
              final displayName =
                  state.uri.queryParameters['displayName'] ?? '';
              return NoTransitionPage(
                child: DiffViewerScreen(
                  projectId: projectId,
                  documentId: documentId,
                  displayName: displayName,
                ),
              );
            },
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

class _AppShell extends StatefulWidget {
  final Widget child;
  final Widget? floatingActionButton;

  const _AppShell({required this.child, this.floatingActionButton});

  @override
  State<_AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<_AppShell> {
  bool _hasBoundProviders = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasBoundProviders) {
      _hasBoundProviders = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _bindProviders();
        _checkSherpaModels();
      });
    }
  }

  void _bindProviders() {
    try {
      final orchestrator = context.read<VoiceChatOrchestrator>();
      if (orchestrator.isBound) return;
      final chatProvider = context.read<ChatProvider>();
      orchestrator.bindProviders(
        chatProvider: chatProvider,
        ttsProvider: chatProvider.ttsProvider!,
        serviceProvider: context.read<VoiceChatServiceProvider>(),
        settingsProvider: context.read<SettingsProvider>(),
        projectProvider: context.read<ProjectProvider>(),
        memoryService: getIt<MemoryService>(),
        chatRepository: getIt<ChatRepository>(),
        projectRepository: getIt<ProjectRepository>(),
        soundAlertProvider: context.read<SoundAlertProvider>(),
      );
      debugPrint('VoiceChatOrchestrator providers 绑定成功');
    } catch (e) {
      debugPrint('绑定 Orchestrator providers 失败: $e');
    }
  }

  Future<void> _checkSherpaModels() async {
    final orchestrator = context.read<VoiceChatOrchestrator>();
    if (orchestrator.modelsReady || orchestrator.isDownloading) return;

    final decompressService = ResourceDecompressService();
    final needsDecompress = await decompressService.needsDecompress(
      currentAppVersion: '2',
    );

    if (!needsDecompress) {
      debugPrint('资源版本匹配，静默检查模型文件...');
      await orchestrator.ensureModelsReady();
      return;
    }

    if (!mounted) return;
    final shouldDownload = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('语音识别模型'),
        content: const Text(
          '语音识别模型需要从 APK 中解压到本地才能使用。\n\n'
          '首次使用会自动解压，是否现在执行？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('稍后'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('解压'),
          ),
        ],
      ),
    );

    if (shouldDownload == true && mounted) {
      await orchestrator.ensureModelsReady();
      await decompressService.recordDecompressComplete('2');
    }
  }

  static const _swipeDisabledPrefixes = [
    '/settings',
    '/document-viewer',
    '/diff-viewer',
    '/projects/new',
  ];

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final swipeEnabled =
        !_swipeDisabledPrefixes.any((prefix) => location.startsWith(prefix));

    return DualSidebarScaffold(
      key: dualSidebarKey,
      leftSidebar: const AppSidebar(),
      rightSidebar: const SizedBox.shrink(),
      enableRightSidebar: false,
      swipeEnabled: swipeEnabled,
      floatingActionButton: widget.floatingActionButton,
      body: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          final sidebar = dualSidebarKey.currentState;
          if (sidebar != null && sidebar.currentState != SidebarState.closed) {
            sidebar.closeAll();
            return;
          }
          final location = GoRouterState.of(context).matchedLocation;
          if (location == '/chat') {
            final chatProvider = context.read<ChatProvider>();
            final projectProvider = context.read<ProjectProvider>();
            if (chatProvider.currentChat != null) {
              chatProvider.clearCurrentChat();
              context.read<NavigationStackProvider>().clearHistory();
              return;
            }
            if (!projectProvider.currentProject.isDefault) {
              projectProvider.clearCurrentProject();
              chatProvider.loadChats(Project.defaultId);
              chatProvider.clearCurrentChat();
              context.read<NavigationStackProvider>().clearHistory();
              return;
            }
          }
          final navStack = context.read<NavigationStackProvider>();
          if (navStack.canGoBack) {
            context.go(navStack.goBack()!);
          }
        },
        child: widget.child,
      ),
    );
  }
}
