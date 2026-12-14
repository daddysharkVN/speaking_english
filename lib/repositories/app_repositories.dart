import '../models/lesson.dart';
import '../models/progress.dart';
import '../models/speech_attempt.dart';
import '../models/topic.dart';
import '../models/user.dart';
import '../services/lessons_service.dart';
import '../services/speech_service.dart';
import '../services/topics_service.dart';
import '../services/users_service.dart';

class TopicsRepository {
  final TopicsService _service;
  TopicsRepository(this._service);
  Future<List<Topic>> getTopics() => _service.getTopics();
}

class LessonsRepository {
  final LessonsService _service;
  LessonsRepository(this._service);
  Future<Lesson> getLesson(String id) => _service.getLesson(id);
  Future<Lesson> getDailyLesson(String userId) =>
      _service.getDailyLesson(userId);
}

class UsersRepository {
  final UsersService _service;
  UsersRepository(this._service);
  Future<UserProfile> getUser(String userId) => _service.getUser(userId);
  Future<UserProgress> getProgress(String userId) =>
      _service.getProgress(userId);
}

class SpeechRepository {
  final SpeechService _service;
  SpeechRepository(this._service);

  Future<SpeechAnalysis> analyzeRecording(
    String filePath, {
    required String expectedText,
    String contentId = '',
    String contentType = 'free',
    String topicKey = '',
  }) => _service.analyzeAudioFile(
    filePath,
    expectedText: expectedText,
    contentId: contentId,
    contentType: contentType,
    topicKey: topicKey,
  );
}
