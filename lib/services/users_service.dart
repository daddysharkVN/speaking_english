import 'package:dio/dio.dart';
import '../api/endpoints.dart';
import '../models/user.dart';
import '../models/progress.dart';

class UsersService {
  final Dio _client;
  UsersService(this._client);

  Future<UserProfile> getUser(String userId) async {
    try {
      final response = await _client.get('${Endpoints.users}/$userId');
      return UserProfile.fromJson(response.data);
    } catch (_) {
      return UserProfile(
        userId: userId,
        level: 'intermediate',
        interests: ['Technology', 'Psychology', 'Education'],
      );
    }
  }

  Future<UserProgress> getProgress(String userId) async {
    try {
      final response = await _client.get('${Endpoints.users}/$userId/progress');
      return UserProgress.fromJson(response.data);
    } catch (_) {
      return UserProgress(
        lessonsCompleted: 14,
        speakingMinutes: 85,
        vocabularyMastered: 120,
        streakDays: 6,
      );
    }
  }
}

