import 'package:get_it/get_it.dart';
import 'package:flutter/material.dart';
import 'package:openai_dart/openai_dart.dart' as oai;
import 'package:provider/provider.dart';

import 'database/database.dart';
import 'database/daos/project_dao.dart';
import 'database/daos/message_dao.dart';
import 'database/daos/chat_dao.dart';
import 'database/daos/filter_rule_dao.dart';
import 'database/daos/document_meta_dao.dart';
import 'database/daos/memory_dao.dart';
import 'database/daos/favorite_dao.dart';
import 'database/daos/provider_config_dao.dart';
import 'data/repositories/project_repository.dart';
import 'data/repositories/chat_repository.dart';
import 'data/repositories/document_repository.dart';
import 'data/repositories/nonsense_filter_repository.dart';
import 'services/nonsense_filter_service.dart';
import 'services/diff_service.dart';
import 'services/document_service.dart';
import 'services/memory_service.dart';
import 'services/favorite_service.dart';
import 'services/embedding_service.dart';
import 'services/tool_executor.dart';
import 'services/search_service.dart';
import 'providers/settings_provider.dart';
import 'providers/project_provider.dart';
import 'providers/chat_provider.dart';
import 'providers/recording_provider.dart';
import 'providers/tts_provider.dart';
import 'providers/voice_chat_service_provider.dart';
import 'providers/voice_chat_orchestrator.dart';
import 'providers/navigation_stack_provider.dart';
import 'providers/sound_alert_provider.dart';
import 'services/sound_alert_service.dart';
import 'utils/document_path_resolver.dart';

final getIt = GetIt.instance;

Future<void> configureDependencies() async {
  // ─── 数据库层 ─────────────────────────────────────────────
  getIt.registerSingleton<AppDatabase>(AppDatabase());

  // ─── DAO 层 ──────────────────────────────────────────────
  getIt.registerSingleton<ProjectDao>(ProjectDao(getIt<AppDatabase>()));
  getIt.registerSingleton<MessageDao>(MessageDao(getIt<AppDatabase>()));
  getIt.registerSingleton<ChatDao>(ChatDao(getIt<AppDatabase>()));
  getIt.registerSingleton<FilterRuleDao>(FilterRuleDao(getIt<AppDatabase>()));
  getIt.registerSingleton<DocumentMetaDao>(
      DocumentMetaDao(getIt<AppDatabase>()));
  getIt.registerSingleton<MemoryDao>(MemoryDao(getIt<AppDatabase>()));
  getIt.registerSingleton<FavoriteDao>(FavoriteDao(getIt<AppDatabase>()));
  getIt.registerSingleton<ProviderConfigDao>(
      ProviderConfigDao(getIt<AppDatabase>()));

  // ─── Repository 层 ────────────────────────────────────────
  getIt.registerSingleton<ProjectRepository>(
    ProjectRepository(dao: getIt<ProjectDao>()),
  );

  // ─── SettingsProvider（需要异步初始化，提前注册供 EmbeddingService 使用）────
  final settingsProvider = SettingsProvider();
  await settingsProvider.loadSettings();
  getIt.registerSingleton<SettingsProvider>(settingsProvider);

  // ─── Service 层 (依赖 Repository) ────────────────────────────
  getIt.registerSingleton<NonsenseFilterService>(NonsenseFilterService());
  getIt.registerSingleton<DiffService>(DiffService());
  getIt.registerSingleton<DocumentPathResolver>(DocumentPathResolver());
  getIt.registerSingleton<DocumentService>(
    DocumentService(
      pathResolver: getIt<DocumentPathResolver>(),
      metaDao: getIt<DocumentMetaDao>(),
      diffService: getIt<DiffService>(),
    ),
  );

  getIt.registerSingleton<DocumentRepository>(
    DocumentRepository(documentService: getIt<DocumentService>()),
  );

  getIt.registerLazySingleton<EmbeddingService>(() {
    final settings = getIt<SettingsProvider>().settings;
    return EmbeddingService(
      baseUrl: settings.embeddingBaseUrl,
      apiKey: settings.embeddingApiKey,
      model: settings.embeddingModel,
      endpoint: settings.embeddingEndpoint,
    );
  });

  // MemoryService 使用 lazy 回调获取 LLM 能力（运行时从 ChatRepository 获取）
  getIt.registerSingleton<MemoryService>(
    MemoryService(
      memoryDao: getIt<MemoryDao>(),
      llmCall: ({
        required List<oai.ChatMessage> messages,
        required String model,
        double temperature = 0.7,
      }) =>
          getIt<ChatRepository>().callLlmSync(
        messages: messages,
        model: model,
        temperature: temperature,
      ),
      isLlmAvailable: () => getIt<ChatRepository>().isLlmAvailable,
      embeddingService: getIt<EmbeddingService>(),
    ),
  );

  getIt.registerSingleton<FavoriteService>(
    FavoriteService(dao: getIt<FavoriteDao>()),
  );

  final savedSettings = settingsProvider.settings;
  getIt.registerSingleton<SearchService>(SearchService(
    engine: savedSettings.searchEngine,
    apiKey: savedSettings.searchApiKey,
  ));

  getIt.registerSingleton<ToolExecutor>(
    ToolExecutor(
      searchService: getIt<SearchService>(),
      documentService: getIt<DocumentService>(),
      projectRepository: getIt<ProjectRepository>(),
      memoryService: getIt<MemoryService>(),
      favoriteService: getIt<FavoriteService>(),
    ),
  );

  getIt.registerSingleton<ChatRepository>(
    ChatRepository(
      chatDao: getIt<ChatDao>(),
      messageDao: getIt<MessageDao>(),
      toolExecutor: getIt<ToolExecutor>(),
      searchService: getIt<SearchService>(),
      documentService: getIt<DocumentService>(),
      memoryService: getIt<MemoryService>(),
      providerConfigDao: getIt<ProviderConfigDao>(),
    ),
  );
  getIt.registerSingleton<NonsenseFilterRepository>(
    NonsenseFilterRepository(
      filterService: getIt<NonsenseFilterService>(),
      dao: getIt<FilterRuleDao>(),
    ),
  );

  // ─── Provider 层（使用 factory 每次创建新实例）────────────
  // 注意：这些 Provider 需要在 Widget 树中通过 Provider 包裹
  // 这里注册是为了可以在测试中被 mock
  getIt.registerFactory<ProjectProvider>(
    () => ProjectProvider(
      repository: getIt<ProjectRepository>(),
      documentRepository: getIt<DocumentRepository>(),
    )..loadProjects(),
  );
  getIt.registerFactory<ChatProvider>(
    () => ChatProvider(
      repository: getIt<ChatRepository>(),
      favoriteService: getIt<FavoriteService>(),
      ttsProvider: getIt<TtsProvider>(),
    ),
  );

  getIt<DocumentRepository>().onDocumentChanged = () {
    try {
      getIt<ProjectProvider>().loadProjects();
    } catch (_) {}
  };
  getIt.registerFactory<RecordingProvider>(() => RecordingProvider());
  getIt.registerFactory<TtsProvider>(() => TtsProvider());
  getIt.registerFactory<VoiceChatServiceProvider>(
    () => VoiceChatServiceProvider()..init(),
  );
  getIt.registerFactory<VoiceChatOrchestrator>(
    () => VoiceChatOrchestrator(),
  );

  // ─── SoundAlertProvider（需要 SoundAlertService）───────────
  getIt.registerFactory<SoundAlertProvider>(
    () => SoundAlertProvider(soundAlertService: SoundAlertService()),
  );

  // ─── NavigationStackProvider（全局路由历史管理）─────────────
  getIt.registerLazySingleton<NavigationStackProvider>(
    () => NavigationStackProvider(),
  );

  // ─── SettingsProvider 回调（配置变更时重建 EmbeddingService）────
  settingsProvider.onEmbeddingConfigChanged = rebuildEmbeddingService;
}

void disposeDependencies() {
  getIt<AppDatabase>().dispose();
}

void rebuildEmbeddingService() {
  getIt.resetLazySingleton<EmbeddingService>();
  getIt<MemoryService>().updateEmbeddingService(getIt<EmbeddingService>());
}

// ─── 辅助 Widget：自动注入 Provider ─────────────────────────
class InjectedProviders extends StatelessWidget {
  final Widget child;

  const InjectedProviders({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: getIt<SettingsProvider>()),
        ChangeNotifierProvider.value(value: getIt<ProjectProvider>()),
        ChangeNotifierProvider.value(value: getIt<ChatProvider>()),
        ChangeNotifierProvider.value(value: getIt<RecordingProvider>()),
        ChangeNotifierProvider.value(value: getIt<TtsProvider>()),
        ChangeNotifierProvider.value(value: getIt<VoiceChatServiceProvider>()),
        ChangeNotifierProvider.value(value: getIt<VoiceChatOrchestrator>()),
        ChangeNotifierProvider.value(value: getIt<SoundAlertProvider>()),
        ChangeNotifierProvider.value(value: getIt<NavigationStackProvider>()),
      ],
      child: child,
    );
  }
}
