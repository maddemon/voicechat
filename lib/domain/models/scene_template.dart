enum SceneType { creative, casual, learning, coding, translation, roleplay }

enum OutputFormat { plain, structuredOptions, bilingual }

class PromptField {
  final String key;
  final String label;
  final String placeholder;
  final bool multiline;
  final bool required;

  const PromptField({
    required this.key,
    required this.label,
    required this.placeholder,
    this.multiline = false,
    this.required = false,
  });
}

class SceneTemplate {
  final SceneType type;
  final String label;
  final String description;
  final String defaultPrompt;
  final Set<String> enabledTools;
  final bool requiresConfirmation;
  final bool proactiveQuestioning;
  final OutputFormat outputFormat;
  final String icon;
  final List<PromptField> promptFields;

  const SceneTemplate({
    required this.type,
    required this.label,
    required this.description,
    required this.defaultPrompt,
    required this.enabledTools,
    this.requiresConfirmation = false,
    this.proactiveQuestioning = false,
    this.outputFormat = OutputFormat.plain,
    required this.icon,
    this.promptFields = const [],
  });

  String buildSystemPrompt(Map<String, String> fieldValues) {
    final buffer = StringBuffer(defaultPrompt);
    for (final field in promptFields) {
      final value = fieldValues[field.key];
      if (value != null && value.isNotEmpty) {
        buffer.writeln();
        buffer.write('【${field.label}】$value');
      }
    }
    return buffer.toString();
  }
}
