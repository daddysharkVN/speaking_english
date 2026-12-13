import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/api_client.dart';
import '../repositories/app_repositories.dart';
import '../services/lessons_service.dart';
import '../services/speech_service.dart';
import '../services/topics_service.dart';
import '../services/users_service.dart';

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient('http://localhost:3000');
});

final topicsRepoProvider = Provider<TopicsRepository>((ref) {
  return TopicsRepository(TopicsService(ref.watch(apiClientProvider).client));
});

final lessonsRepoProvider = Provider<LessonsRepository>((ref) {
  return LessonsRepository(LessonsService(ref.watch(apiClientProvider).client));
});

final usersRepoProvider = Provider<UsersRepository>((ref) {
  return UsersRepository(UsersService(ref.watch(apiClientProvider).client));
});

final speechRepoProvider = Provider<SpeechRepository>((ref) {
  return SpeechRepository(SpeechService(ref.watch(apiClientProvider).client));
});

