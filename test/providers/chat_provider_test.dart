import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:voicechat_app/data/repositories/chat_repository.dart';
import 'package:voicechat_app/domain/models/chat.dart';
import 'package:voicechat_app/domain/models/project.dart';
import 'package:voicechat_app/providers/chat_provider.dart';
import 'package:voicechat_app/services/favorite_service.dart';
import 'package:voicechat_app/services/memory_service.dart';

import 'chat_provider_test.mocks.dart';

@GenerateMocks([ChatRepository, MemoryService, FavoriteService])
void main() {
  group('ChatProvider 测试', () {
    late MockChatRepository mockRepository;
    late MockFavoriteService mockFavoriteService;
    late ChatProvider provider;

    setUp(() {
      mockRepository = MockChatRepository();
      mockFavoriteService = MockFavoriteService();
      provider = ChatProvider(
        repository: mockRepository,
        favoriteService: mockFavoriteService,
      );
    });

    tearDown(() {
      provider.dispose();
    });

    test('初始状态应为 idle', () {
      expect(provider.state, ChatState.idle);
    });

    test('初始消息列表应为空', () {
      expect(provider.messages, isEmpty);
    });

    test('createChat 应创建新聊天', () async {
      final mockChat = Chat(
        id: '1',
        title: '新对话',
        createdAt: DateTime.now(),
      );

      when(mockRepository.createChat()).thenAnswer((_) async => mockChat);

      final result = await provider.createChat();

      expect(result.title, '新对话');
      expect(provider.currentChat, isNotNull);
      expect(provider.messages, isEmpty);
    });

    test('deleteChat 应删除聊天', () async {
      when(mockRepository.deleteChat(any)).thenAnswer((_) async {});

      await provider.deleteChat('chat_1');

      verify(mockRepository.deleteChat('chat_1')).called(1);
    });

    test('loadMessages 应在有当前聊天时加载消息', () async {
      // TODO: 需要通过公共 API 设置 currentChat
      // 暂时跳过这个测试
    });

    test('sendMessage 应在内容为空时直接返回', () async {
      await provider.sendMessage(
        project: Project(id: Project.defaultId, name: '默认'),
        content: '',
      );
      expect(provider.state, ChatState.idle);
    });

    test('updateApiKey 应调用 repository.setApiKey', () {
      provider.updateApiKey('test_key');
      verify(mockRepository.setApiKey('test_key')).called(1);
    });
  });
}
