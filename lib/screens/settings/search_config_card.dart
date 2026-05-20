import 'package:flutter/material.dart';

import '../../domain/models/settings.dart';
import 'status_badge.dart';

/// 联网搜索配置卡片
class SearchConfigCard extends StatefulWidget {
  final SearchEngine searchEngine;
  final TextEditingController apiKeyController;
  final ValueChanged<SearchEngine> onSearchEngineChanged;
  final VoidCallback onScheduleSave;

  const SearchConfigCard({
    super.key,
    required this.searchEngine,
    required this.apiKeyController,
    required this.onSearchEngineChanged,
    required this.onScheduleSave,
  });

  @override
  State<SearchConfigCard> createState() => _SearchConfigCardState();
}

class _SearchConfigCardState extends State<SearchConfigCard> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.language, color: theme.colorScheme.primary),
                const SizedBox(width: 8.0),
                Text('联网搜索', style: theme.textTheme.titleMedium),
                const Spacer(),
                StatusBadge(
                  isReady: widget.searchEngine == SearchEngine.duckduckgo ||
                      widget.apiKeyController.text.isNotEmpty,
                  readyText: switch (widget.searchEngine) {
                    SearchEngine.duckduckgo => '免费，需翻墙',
                    SearchEngine.bing => 'Bing 已就绪',
                    SearchEngine.yandex => 'Yandex 已就绪',
                  },
                  pendingText: '待配置',
                  readyColor: widget.searchEngine == SearchEngine.duckduckgo
                      ? Colors.orange
                      : Colors.green,
                ),
              ],
            ),
            const SizedBox(height: 12.0),
            DropdownButtonFormField<SearchEngine>(
              initialValue: widget.searchEngine,
              decoration: const InputDecoration(
                labelText: '搜索引擎',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: SearchEngine.duckduckgo,
                  child: Text('DuckDuckGo（免费）'),
                ),
                DropdownMenuItem(
                  value: SearchEngine.bing,
                  child: Text('Bing'),
                ),
                DropdownMenuItem(
                  value: SearchEngine.yandex,
                  child: Text('Yandex'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  widget.onSearchEngineChanged(value);
                  widget.onScheduleSave();
                }
              },
            ),
            if (widget.searchEngine != SearchEngine.duckduckgo) ...[
              const SizedBox(height: 12.0),
              TextField(
                controller: widget.apiKeyController,
                onChanged: (_) => widget.onScheduleSave(),
                decoration: const InputDecoration(
                  labelText: 'API Key',
                  border: OutlineInputBorder(),
                  hintText: '请输入搜索服务 API Key',
                ),
              ),
            ],
            const SizedBox(height: 12.0),
            Text(
              widget.searchEngine == SearchEngine.duckduckgo
                  ? '已启用 DuckDuckGo 免费搜索引擎（需翻墙）'
                  : '请配置对应搜索引擎的 API Key',
              style:
                  TextStyle(color: theme.colorScheme.outline, fontSize: 13.0),
            ),
          ],
        ),
      ),
    );
  }
}
