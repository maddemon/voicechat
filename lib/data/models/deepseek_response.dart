class DeepSeekChatResponse {
  final String id;
  final String model;
  final List<Choice> choices;

  DeepSeekChatResponse({
    required this.id,
    required this.model,
    required this.choices,
  });

  factory DeepSeekChatResponse.fromJson(Map<String, dynamic> json) {
    return DeepSeekChatResponse(
      id: json['id'] as String,
      model: json['model'] as String,
      choices: (json['choices'] as List)
          .map((e) => Choice.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class Choice {
  final int index;
  final MessageDelta delta;
  final String? finishReason;

  Choice({
    required this.index,
    required this.delta,
    this.finishReason,
  });

  factory Choice.fromJson(Map<String, dynamic> json) {
    return Choice(
      index: json['index'] as int,
      delta: MessageDelta.fromJson(json['delta'] as Map<String, dynamic>),
      finishReason: json['finish_reason'] as String?,
    );
  }
}

class MessageDelta {
  final String? role;
  final String? content;

  MessageDelta({this.role, this.content});

  factory MessageDelta.fromJson(Map<String, dynamic> json) {
    return MessageDelta(
      role: json['role'] as String?,
      content: json['content'] as String?,
    );
  }
}