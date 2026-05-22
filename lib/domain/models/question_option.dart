class QuestionOption {
  final String id;
  final String label;

  const QuestionOption({required this.id, required this.label});

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
      };

  factory QuestionOption.fromJson(Map<String, dynamic> json) => QuestionOption(
        id: json['id'] as String,
        label: json['label'] as String,
      );

  @override
  String toString() => 'QuestionOption(id: $id, label: $label)';
}
