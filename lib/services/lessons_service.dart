import 'package:dio/dio.dart';
import '../api/endpoints.dart';
import '../models/lesson.dart';

class LessonsService {
  final Dio _client;
  LessonsService(this._client);

  Future<Lesson> getLesson(String lessonId) async {
    try {
      final response = await _client.get('${Endpoints.lessons}/$lessonId');
      return Lesson.fromJson(response.data);
    } catch (_) {
      return _mockLesson(lessonId);
    }
  }

  Future<Lesson> getDailyLesson(String userId) async {
    try {
      final response = await _client.get('${Endpoints.lessons}/daily/$userId');
      return Lesson.fromJson(response.data);
    } catch (_) {
      return _mockLesson('daily_01');
    }
  }

  Lesson _mockLesson(String id) {
    return Lesson(
      lessonId: id,
      topicId: 't1',
      title: 'Do schools kill creativity?',
      summary:
          'This talk explores how traditional education systems prioritize academic conformity over creative exploration, arguing that divergent thinking should be nurtured equally alongside literacy.',
      excerpt: '"Creativity now is as important in education as literacy, and we should treat it with the same status."',
      difficulty: 'intermediate',
      vocabulary: [
        VocabularyItem(
          word: 'divergent',
          level: 'C1',
          definition: 'Tending to be different or develop in different directions.',
        ),
        VocabularyItem(
          word: 'stigmatize',
          level: 'C1',
          definition: 'Describe or regard as worthy of disgrace or great disapproval.',
        ),
        VocabularyItem(
          word: 'profound',
          level: 'B2',
          definition: 'Very great or intense; having deep insight.',
        ),
      ],
      speakingPrompts: [
        'Do you agree that schools focus too much on avoiding mistakes rather than encouraging creativity?',
        'Describe a time when taking a creative risk helped you solve a problem.',
        'How would you redesign one class in school to make it more engaging?',
      ],
    );
  }
}

