import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../audio/audio_recorder_service.dart';
import '../audio/reference_tts_service.dart';
import '../audio/user_audio_player_service.dart';
import '../repositories/app_repositories.dart';
import '../repositories/ted_talks_repository.dart';
import '../services/lessons_service.dart';
import '../services/speech_service.dart';
import '../services/ted_talks_service.dart';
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

// --- TED Talks (fetched directly from ted.com GraphQL) --------------------

final tedTalksServiceProvider = Provider<TedTalksService>((ref) {
  return TedTalksService();
});

final tedTalksCacheStoreProvider = Provider<TedTalksCacheStore>((ref) {
  return TedTalksCacheStore();
});

final tedTalksRepositoryProvider = Provider<TedTalksRepository>((ref) {
  return TedTalksRepository(
    ref.watch(tedTalksServiceProvider),
    ref.watch(tedTalksCacheStoreProvider),
  );
});

// --- Audio services (disposed with their providers) -----------------------

final audioRecorderServiceProvider = Provider<AudioRecorderService>((ref) {
  final service = AudioRecorderService();
  ref.onDispose(service.dispose);
  return service;
});

final referenceTtsServiceProvider = Provider<ReferenceTtsService>((ref) {
  final service = ReferenceTtsService();
  ref.onDispose(service.dispose);
  return service;
});

final userAudioPlayerServiceProvider = Provider<UserAudioPlayerService>((ref) {
  final service = UserAudioPlayerService();
  ref.onDispose(service.dispose);
  return service;
});
