import 'filter_category.dart';

class NonsenseFilterRule {
  final String ruleId;
  final String pattern;
  final FilterCategory category;
  final bool enabled;

  RegExp? _compiledPattern;

  NonsenseFilterRule({
    required this.ruleId,
    required this.pattern,
    this.category = FilterCategory.fillerWord,
    this.enabled = true,
  });

  RegExp get compiled {
    return _compiledPattern ??= RegExp(pattern);
  }

  NonsenseFilterRule copyWith({
    String? ruleId,
    String? pattern,
    FilterCategory? category,
    bool? enabled,
  }) {
    final newRule = NonsenseFilterRule(
      ruleId: ruleId ?? this.ruleId,
      pattern: pattern ?? this.pattern,
      category: category ?? this.category,
      enabled: enabled ?? this.enabled,
    );
    if (pattern == null && _compiledPattern != null) {
      newRule._compiledPattern = _compiledPattern;
    }
    return newRule;
  }

  Map<String, dynamic> toMap() {
    return {
      'ruleId': ruleId,
      'pattern': pattern,
      'category': category.name,
      'enabled': enabled,
    };
  }

  factory NonsenseFilterRule.fromMap(Map<String, dynamic> map) {
    return NonsenseFilterRule(
      ruleId: map['ruleId'] as String? ?? '',
      pattern: map['pattern'] as String? ?? '',
      category:
          FilterCategory.fromName(map['category'] as String? ?? 'fillerWord'),
      enabled: map['enabled'] as bool? ?? true,
    );
  }
}
