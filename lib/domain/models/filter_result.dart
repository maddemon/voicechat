class FilterResult {
  final bool isValid;
  final String filteredText;
  final List<String> matchedRules;
  final bool timedOut;

  FilterResult({
    required this.isValid,
    required this.filteredText,
    this.matchedRules = const [],
    this.timedOut = false,
  });

  FilterResult copyWith({
    bool? isValid,
    String? filteredText,
    List<String>? matchedRules,
    bool? timedOut,
  }) {
    return FilterResult(
      isValid: isValid ?? this.isValid,
      filteredText: filteredText ?? this.filteredText,
      matchedRules: matchedRules ?? this.matchedRules,
      timedOut: timedOut ?? this.timedOut,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'isValid': isValid,
      'filteredText': filteredText,
      'matchedRules': matchedRules,
      'timedOut': timedOut,
    };
  }

  factory FilterResult.fromMap(Map<String, dynamic> map) {
    return FilterResult(
      isValid: map['isValid'] as bool? ?? false,
      filteredText: map['filteredText'] as String? ?? '',
      matchedRules: (map['matchedRules'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      timedOut: map['timedOut'] as bool? ?? false,
    );
  }
}
