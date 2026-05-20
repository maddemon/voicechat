import 'package:flutter/foundation.dart';

import '../domain/models/filter_category.dart';
import '../domain/models/filter_result.dart';
import '../domain/models/nonsense_filter_rule.dart';

class NonsenseFilterService {
  List<NonsenseFilterRule> _rules = [];
  List<NonsenseFilterRule> get rules => List.unmodifiable(_rules);

  NonsenseFilterService() {
    _rules = _buildDefaultRules();
  }

  List<NonsenseFilterRule> _buildDefaultRules() {
    return [
      NonsenseFilterRule(
        ruleId: 'filler_word',
        pattern: r'^[嗯啊哦呃唔额]+$',
        category: FilterCategory.fillerWord,
      ),
      NonsenseFilterRule(
        ruleId: 'physiological',
        pattern: r'^(咳嗽|呼吸|打喷嚏|叹气|叹气声|喘气|打嗝)$',
        category: FilterCategory.physiological,
      ),
      NonsenseFilterRule(
        ruleId: 'repetition',
        pattern: r'^(.)\1{2,}$',
        category: FilterCategory.repetition,
      ),
      NonsenseFilterRule(
        ruleId: 'laugh_breath',
        pattern: r'^[哈嘿嘻嘻呼]+$',
        category: FilterCategory.fillerWord,
      ),
    ];
  }

  FilterResult filter(String asrText) {
    if (asrText.trim().isEmpty) {
      return FilterResult(
        isValid: false,
        filteredText: asrText,
        matchedRules: [],
      );
    }

    final enabledRules = _rules.where((r) => r.enabled).toList();
    return _filterWithTimeout(asrText, enabledRules);
  }

  FilterResult _filterWithTimeout(
    String asrText,
    List<NonsenseFilterRule> enabledRules,
  ) {
    final matchedRules = <String>[];
    final trimmed = asrText.trim();

    for (final rule in enabledRules) {
      try {
        if (rule.compiled.hasMatch(trimmed)) {
          matchedRules.add(rule.ruleId);
        }
      } catch (e) {
        debugPrint('[NonsenseFilter] 规则 ${rule.ruleId} 匹配失败: $e');
      }
    }

    if (matchedRules.isEmpty) {
      return FilterResult(
        isValid: true,
        filteredText: asrText,
        matchedRules: [],
      );
    }

    final hasEffectiveContent =
        _containsEffectiveContent(trimmed, enabledRules);
    if (hasEffectiveContent) {
      return FilterResult(
        isValid: true,
        filteredText: asrText,
        matchedRules: matchedRules,
      );
    }

    return FilterResult(
      isValid: false,
      filteredText: asrText,
      matchedRules: matchedRules,
    );
  }

  bool _containsEffectiveContent(
    String text,
    List<NonsenseFilterRule> enabledRules,
  ) {
    var cleanedText = text;
    for (final rule in enabledRules) {
      try {
        cleanedText = cleanedText.replaceAll(rule.compiled, '');
      } catch (_) {}
    }
    cleanedText = cleanedText.replaceAll(RegExp(r'[，。！？、；：""' '（）\s]'), '');
    return cleanedText.trim().isNotEmpty;
  }

  void loadRules(List<NonsenseFilterRule> rules) {
    _rules = List.from(rules);
    debugPrint('[NonsenseFilter] 加载 ${_rules.length} 条规则');
  }

  void addRule(NonsenseFilterRule rule) {
    final idx = _rules.indexWhere((r) => r.ruleId == rule.ruleId);
    if (idx >= 0) {
      _rules[idx] = rule;
    } else {
      _rules.add(rule);
    }
  }

  void removeRule(String ruleId) {
    _rules.removeWhere((r) => r.ruleId == ruleId);
  }

  void resetToDefaults() {
    _rules = _buildDefaultRules();
  }
}
