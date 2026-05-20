class SearchResult {
  final String title;
  final String link;
  final String snippet;
  final int position;

  SearchResult({
    required this.title,
    required this.link,
    required this.snippet,
    required this.position,
  });

  factory SearchResult.fromJson(Map<String, dynamic> json) {
    return SearchResult(
      title: json['title'] as String? ?? '',
      link: json['link'] as String? ?? json['url'] as String? ?? '',
      snippet: json['snippet'] as String? ?? '',
      position: json['position'] as int? ?? 0,
    );
  }

  String toFormattedString() {
    return '$position. $title\n   $snippet\n   $link';
  }
}
