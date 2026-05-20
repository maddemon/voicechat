enum FilterCategory {
  fillerWord,
  physiological,
  repetition;

  static FilterCategory fromName(String name) {
    return FilterCategory.values.firstWhere(
      (e) => e.name == name,
      orElse: () => FilterCategory.fillerWord,
    );
  }
}
