class UserProgress {
  final int lessonsCompleted;
  final int speakingMinutes;
  final int vocabularyMastered;
  final int streakDays;

  UserProgress({
    required this.lessonsCompleted,
    required this.speakingMinutes,
    required this.vocabularyMastered,
    required this.streakDays,
  });

  factory UserProgress.fromJson(Map<String, dynamic> json) {
    return UserProgress(
      lessonsCompleted: json['lessons_completed'] ?? 0,
      speakingMinutes: json['speaking_minutes'] ?? 0,
      vocabularyMastered: json['vocabulary_mastered'] ?? 0,
      streakDays: json['streak_days'] ?? 0,
    );
  }
}

