class Topic {
  final String topicId;
  final String title;
  final String speaker;
  final List<String> tags;
  final String excerpt;
  final String difficulty;

  Topic({
    required this.topicId,
    required this.title,
    required this.speaker,
    required this.tags,
    required this.excerpt,
    required this.difficulty,
  });

  factory Topic.fromJson(Map<String, dynamic> json) {
    return Topic(
      topicId: json['topic_id'] ?? '',
      title: json['title'] ?? '',
      speaker: json['speaker'] ?? 'TED Speaker',
      tags: List<String>.from(json['tags'] ?? []),
      excerpt: json['excerpt'] ?? '',
      difficulty: json['difficulty'] ?? 'intermediate',
    );
  }
}

