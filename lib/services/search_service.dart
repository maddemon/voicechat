import 'package:dio/dio.dart';
import 'package:html/parser.dart' as parser;
import 'package:xml/xml.dart' as xml;

import '../config/app_config.dart';
import '../data/models/search_result.dart';
import '../domain/models/settings.dart';

class SearchService {
  final Dio _dio;
  SearchEngine _engine;
  String _apiKey;
  String _apiUser;

  SearchService({
    Dio? dio,
    SearchEngine engine = SearchEngine.duckduckgo,
    String apiKey = '',
    String apiUser = '',
  })  : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout:
                  const Duration(milliseconds: AppConfig.searchTimeout),
              receiveTimeout:
                  const Duration(milliseconds: AppConfig.searchTimeout),
            )),
        _engine = engine,
        _apiKey = apiKey,
        _apiUser = apiUser;

  bool get hasApiKey {
    if (_engine == SearchEngine.duckduckgo) return true;
    return _apiKey.isNotEmpty;
  }

  String get engineName => _engine.name;

  void updateConfig({
    required SearchEngine engine,
    String apiKey = '',
    String apiUser = '',
  }) {
    _engine = engine;
    _apiKey = apiKey;
    _apiUser = apiUser;
  }

  Future<List<SearchResult>> search(String query, {int limit = 8}) async {
    switch (_engine) {
      case SearchEngine.duckduckgo:
        return _searchDuckDuckGo(query, limit: limit);
      case SearchEngine.bing:
        return _searchBing(query, limit: limit);
      case SearchEngine.yandex:
        return _searchYandex(query, limit: limit);
    }
  }

  Future<String> searchAsText(String query, {int limit = 8}) async {
    try {
      final results = await search(query, limit: limit);
      if (results.isEmpty) return '未找到相关搜索结果。';
      final engineName = switch (_engine) {
        SearchEngine.duckduckgo => 'DuckDuckGo',
        SearchEngine.bing => 'Bing',
        SearchEngine.yandex => 'Yandex',
      };
      final lines = StringBuffer('搜索结果（$engineName）：\n\n');
      for (final r in results) {
        lines.writeln(r.toFormattedString());
        lines.writeln();
      }
      return lines.toString().trim();
    } catch (e) {
      if (e is DioException) {
        if (e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.connectionError) {
          return '网络连接失败，请检查网络或更换搜索引擎。';
        }
        if (e.type == DioExceptionType.badResponse) {
          if (e.response?.statusCode == 401 || e.response?.statusCode == 403) {
            return '搜索失败：API Key 无效或已过期，请在设置中检查搜索引擎配置。';
          }
        }
      }
      return '搜索失败: $e';
    }
  }

  Future<List<SearchResult>> _searchDuckDuckGo(
    String query, {
    int limit = 8,
  }) async {
    final response = await _dio.get(
      'https://html.duckduckgo.com/html/',
      queryParameters: {'q': query},
      options: Options(
        headers: {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
              'AppleWebKit/537.36 (KHTML, like Gecko) '
              'Chrome/120.0.0.0 Safari/537.36',
        },
      ),
    );

    final document = parser.parse(response.data as String);
    final results = document.querySelectorAll('.result');

    if (results.isEmpty) return [];

    final list = <SearchResult>[];
    for (var i = 0; i < results.length && list.length < limit; i++) {
      final el = results[i];
      final titleEl = el.querySelector('.result__title a');
      final snippetEl = el.querySelector('.result__snippet');

      final title = titleEl?.text.trim() ?? '';
      final link = titleEl?.attributes['href'] ?? '';
      final snippet = snippetEl?.text.trim() ?? '';

      if (title.isNotEmpty && link.isNotEmpty) {
        list.add(SearchResult(
          title: title,
          link: link,
          snippet: snippet,
          position: i + 1,
        ));
      }
    }

    return list;
  }

  Future<List<SearchResult>> _searchBing(
    String query, {
    int limit = 8,
  }) async {
    final response = await _dio.get(
      'https://api.bing.microsoft.com/v7.0/search',
      queryParameters: {'q': query, 'count': limit, 'mkt': 'zh-CN'},
      options: Options(
        headers: {'Ocp-Apim-Subscription-Key': _apiKey},
      ),
    );

    final data = response.data as Map<String, dynamic>;
    final webPages = data['webPages'] as Map<String, dynamic>?;
    if (webPages == null) return [];

    final values = webPages['value'] as List?;
    if (values == null) return [];

    return values
        .asMap()
        .entries
        .map((entry) {
          final item = entry.value as Map<String, dynamic>;
          return SearchResult(
            title: item['name'] as String? ?? '',
            link: item['url'] as String? ?? '',
            snippet: item['snippet'] as String? ?? '',
            position: entry.key + 1,
          );
        })
        .where((r) => r.title.isNotEmpty && r.link.isNotEmpty)
        .toList();
  }

  Future<List<SearchResult>> _searchYandex(
    String query, {
    int limit = 8,
  }) async {
    final response = await _dio.get(
      'https://yandex.com/search/xml',
      queryParameters: {
        'user': _apiUser,
        'key': _apiKey,
        'query': query,
        'lr': 115,
      },
    );

    final doc = xml.XmlDocument.parse(response.data as String);
    final groups = doc.findAllElements('group');

    final list = <SearchResult>[];
    int pos = 0;
    for (final group in groups) {
      if (list.length >= limit) break;
      final documents = group.findElements('documents');
      for (final docs in documents) {
        for (final document in docs.findElements('document')) {
          if (list.length >= limit) break;
          pos++;

          final url =
              document.findElements('url').firstOrNull?.innerText.trim() ?? '';

          String extractText(String tag) {
            final elements = document.findElements(tag);
            if (elements.isEmpty) return '';
            return elements.first.innerText.trim();
          }

          final title = extractText('title');
          final snippet = extractText('headline');

          if (title.isNotEmpty && url.isNotEmpty) {
            list.add(SearchResult(
              title: title,
              link: url,
              snippet: snippet,
              position: pos,
            ));
          }
        }
      }
    }

    return list;
  }
}
