import 'package:dio/dio.dart';
import '../api/endpoints.dart';
import '../models/topic.dart';

class TopicsService {
  final Dio _client;
  TopicsService(this._client);

  Future<List<Topic>> getTopics() async {
    try {
      final response = await _client.get(Endpoints.topics);
      return (response.data as List)
          .map((json) => Topic.fromJson(json))
          .toList();
    } catch (_) {
      // Fallback mock data when backend is offline
      return [
        Topic(
          topicId: 't1',
          title: 'Do schools kill creativity?',
          speaker: 'Sir Ken Robinson',
          tags: ['Education', 'Creativity', 'Culture'],
          excerpt: 'Creativity now is as important in education as literacy.',
          difficulty: 'intermediate',
        ),
        Topic(
          topicId: 't2',
          title: 'How great leaders inspire action',
          speaker: 'Simon Sinek',
          tags: ['Leadership', 'Business', 'Psychology'],
          excerpt: 'People don’t buy what you do; they buy why you do it.',
          difficulty: 'intermediate',
        ),
        Topic(
          topicId: 't3',
          title: 'The power of vulnerability',
          speaker: 'Brené Brown',
          tags: ['Psychology', 'Personal Growth'],
          excerpt: 'Vulnerability is the birthplace of innovation, creativity and change.',
          difficulty: 'advanced',
        ),
      ];
    }
  }
}

