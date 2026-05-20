import 'package:flutter/foundation.dart';

import '../../database/daos/filter_rule_dao.dart';
import '../../domain/models/filter_category.dart';
import '../../domain/models/filter_result.dart';
import '../../domain/models/nonsense_filter_rule.dart';
import '../../services/nonsense_filter_service.dart';

class NonsenseFilterRepository {
  final NonsenseFilterService _filterService;
  final FilterRuleDao _dao;

  NonsenseFilterRepository({
    required NonsenseFilterService filterService,
    required FilterRuleDao dao,
  })  : _filterService = filterService,
        _dao = dao;

  FilterResult filterText(String asrText) {
    return _filterService.filter(asrText);
  }

  Future<void> syncRulesFromDb() async {
    try {
      final rows = await _dao.getAllRules();
      if (rows.isEmpty) {
        debugPrint('[NonsenseFilterRepo] 数据库无规则，使用内置默认规则');
        _filterService.resetToDefaults();
        return;
      }
      final rules = rows.map((row) {
        final category = FilterCategory.values.firstWhere(
          (e) => e.name == row.category.name,
          orElse: () => FilterCategory.fillerWord,
        );
        return NonsenseFilterRule(
          ruleId: row.ruleId,
          pattern: row.pattern,
          category: category,
          enabled: row.enabled,
        );
      }).toList();
      _filterService.loadRules(rules);
    } catch (e) {
      debugPrint('[NonsenseFilterRepo] 规则加载失败，使用默认规则: $e');
      _filterService.resetToDefaults();
    }
  }
}
