class DialogueTurn {
  final String speaker;
  final String role;
  final String text;

  const DialogueTurn({
    required this.speaker,
    required this.role,
    required this.text,
  });

  factory DialogueTurn.fromJson(Map<String, dynamic> json) => DialogueTurn(
    speaker: (json['speaker'] as String?) ?? '',
    role: (json['role'] as String?) ?? '',
    text: (json['text'] as String?) ?? '',
  );
}

class DialogueVocabulary {
  final String term;
  final String definition;

  const DialogueVocabulary({required this.term, required this.definition});

  factory DialogueVocabulary.fromJson(Map<String, dynamic> json) =>
      DialogueVocabulary(
        term: (json['term'] as String?) ?? '',
        definition: (json['definition'] as String?) ?? '',
      );
}

/// AI-generated (or seeded) office conversation for speaking practice.
class OfficeDialogue {
  final String id;
  final String topic;
  final String title;
  final String level;
  final List<DialogueTurn> turns;
  final List<DialogueVocabulary> vocabulary;

  /// 'groq' | 'seed' | 'seed-fallback' | 'local-seed'
  final String source;

  const OfficeDialogue({
    required this.id,
    required this.topic,
    required this.title,
    required this.level,
    required this.turns,
    this.vocabulary = const [],
    this.source = 'seed',
  });

  factory OfficeDialogue.fromJson(Map<String, dynamic> json) {
    return OfficeDialogue(
      id: (json['id'] as String?) ?? '',
      topic: (json['topic'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Office conversation',
      level: (json['level'] as String?) ?? 'B1',
      turns: (json['turns'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DialogueTurn.fromJson)
          .where((t) => t.text.isNotEmpty)
          .toList(),
      vocabulary: (json['vocabulary'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DialogueVocabulary.fromJson)
          .toList(),
      source: (json['source'] as String?) ?? 'seed',
    );
  }
}
