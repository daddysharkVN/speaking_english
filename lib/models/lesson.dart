class VocabularyItem {
  final String word;
  final String level;
  final String definition;

  VocabularyItem({
    required this.word,
    required this.level,
    required this.definition,
  });

  factory VocabularyItem.fromJson(Map<String, dynamic> json) {
    return VocabularyItem(
      word: json['word'] ?? '',
      level: json['level'] ?? 'B2',
      definition: json['definition'] ?? '',
    );
  }
}

class Lesson {
  final String lessonId;
  final String topicId;
  final String title;
  final String summary;
  final String excerpt;
  final String difficulty;
  final List<VocabularyItem> vocabulary;
  final List<String> speakingPrompts;

  Lesson({
    required this.lessonId,
    required this.topicId,
    required this.title,
    required this.summary,
    required this.excerpt,
    required this.difficulty,
    this.vocabulary = const [],
    this.speakingPrompts = const [],
  });

  factory Lesson.fromJson(Map<String, dynamic> json) {
    return Lesson(
      lessonId: json['lesson_id'] ?? '',
      topicId: json['topic_id'] ?? '',
      title: json['title'] ?? 'TED Lesson',
      summary: json['summary'] ?? '',
      excerpt: json['excerpt'] ?? '',
      difficulty: json['difficulty'] ?? 'intermediate',
      vocabulary: (json['vocabulary'] as List? ?? [])
          .map((v) => VocabularyItem.fromJson(v))
          .toList(),
      speakingPrompts: List<String>.from(json['speaking_prompts'] ?? []),
    );
  }
}

