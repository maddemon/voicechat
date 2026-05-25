import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:voicechat_app/data/repositories/chat_repository.dart';
import 'package:voicechat_app/data/repositories/project_repository.dart';
import 'package:voicechat_app/database/daos/chat_dao.dart';
import 'package:voicechat_app/database/daos/document_meta_dao.dart';
import 'package:voicechat_app/database/daos/message_dao.dart';
import 'package:voicechat_app/database/daos/project_dao.dart';
import 'package:voicechat_app/database/daos/provider_config_dao.dart';
import 'package:voicechat_app/database/database.dart';
import 'package:voicechat_app/services/asr_service.dart';
import 'package:voicechat_app/services/diff_service.dart';
import 'package:voicechat_app/services/document_service.dart';
import 'package:voicechat_app/services/favorite_service.dart';
import 'package:voicechat_app/services/memory_service.dart';
import 'package:voicechat_app/services/search_service.dart';
import 'package:voicechat_app/services/tool_executor.dart';
import 'package:voicechat_app/utils/document_path_resolver.dart';
import 'package:voicechat_app/domain/models/chat.dart';

import 'chat_repository_test.mocks.dart';

@GenerateMocks([
  AsrService,
  ChatDao,
  MessageDao,
  ProjectDao,
  MemoryService,
  FavoriteService,
])
void main() {
  group('ChatRepository 测试', () {
    late MockAsrService mockAsrService;
    late MockChatDao mockChatDao;
    late MockMessageDao mockMessageDao;
    late ChatRepository repository;

    setUp(() {
      final testDb = AppDatabase();
      mockAsrService = MockAsrService();
      mockChatDao = MockChatDao();
      mockMessageDao = MockMessageDao();
      final mockProjectDao = MockProjectDao();
      final searchService = SearchService();
      final documentService = DocumentService(
        pathResolver: DocumentPathResolver(),
        metaDao: DocumentMetaDao(AppDatabase()),
        diffService: DiffService(),
      );
      repository = ChatRepository(
        asrService: mockAsrService,
        chatDao: mockChatDao,
        messageDao: mockMessageDao,
        toolExecutor: ToolExecutor(
          searchService: searchService,
          documentService: documentService,
          projectRepository: ProjectRepository(dao: mockProjectDao),
          memoryService: MockMemoryService(),
          favoriteService: MockFavoriteService(),
        ),
        searchService: searchService,
        documentService: documentService,
        memoryService: MockMemoryService(),
        providerConfigDao: ProviderConfigDao(testDb),
      );
    });

    test('setApiKey 应更新 API Key', () {
      repository.setApiKey('test_api_key');
      // TODO: 验证 LLM 服务已创建
    });

    test('getRecentChats 应返回最近的聊天', () async {
      final mockChats = [
        Chat(id: '1', title: 'Chat 1', createdAt: DateTime.now()),
        Chat(id: '2', title: 'Chat 2', createdAt: DateTime.now()),
      ];

      when(mockChatDao.getRecent(any)).thenAnswer((_) async => mockChats);

      final result = await repository.getRecentChats(10);

      expect(result.length, 2);
      expect(result[0].title, 'Chat 1');
      verify(mockChatDao.getRecent(10)).called(1);
    });

    test('createChat 应创建新聊天', () async {
      final mockChat = Chat(
        id: '1',
        title: '新对话',
        createdAt: DateTime.now(),
      );

      when(mockChatDao.create(
              projectId: anyNamed('projectId'), title: anyNamed('title')))
          .thenAnswer((_) async => mockChat);

      final result = await repository.createChat();

      expect(result.title, '新对话');
      verify(mockChatDao.create(projectId: null, title: '新对话')).called(1);
    });

    test('deleteChat 应删除聊天及其消息', () async {
      when(mockMessageDao.deleteByChatId(any)).thenAnswer((_) async {});
      when(mockChatDao.delete(any)).thenAnswer((_) async {});

      await repository.deleteChat('chat_1');

      verify(mockMessageDao.deleteByChatId('chat_1')).called(1);
      verify(mockChatDao.delete('chat_1')).called(1);
    });
  });
}
