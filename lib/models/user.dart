class UserProfile {
  final String userId;
  final String level;
  final List<String> interests;

  UserProfile({
    required this.userId,
    required this.level,
    required this.interests,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      userId: json['user_id'] ?? '',
      level: json['level'] ?? 'intermediate',
      interests: List<String>.from(json['interests'] ?? []),
    );
  }
}

