import 'package:dio/dio.dart';

import '../api/endpoints.dart';
import '../models/speech_attempt.dart';

/// Thrown when the AI server cannot analyze (offline, engine down, ...).
/// Callers must surface this as a retryable failure — never substitute
/// fabricated scores.
class SpeechAnalysisUnavailable implements Exception {
  final String message;
  SpeechAnalysisUnavailable(this.message);
  @override
  String toString() => message;
}

/// Sends a practice recording to the AI server (`POST /speech/analyze`):
/// Whisper transcription + expected-text similarity + optional LLM coach.
class SpeechService {
  final Dio _client;
  SpeechService(this._client);

  Future<SpeechAnalysis> analyzeAudioFile(
    String filePath, {
    required String expectedText,
    String contentId = '',
    String contentType = 'free',
    String topicKey = '',
    CancelToken? cancelToken,
  }) async {
    try {
      final formData = FormData.fromMap({
        'audio': await MultipartFile.fromFile(
          filePath,
          filename: filePath.split('/').last,
        ),
        'expected_text': expectedText,
        'content_id': contentId,
        'content_type': contentType,
        'topic_key': topicKey,
      });
      final response = await _client.post<Map<String, dynamic>>(
        Endpoints.speechAnalyze,
        data: formData,
        cancelToken: cancelToken,
        options: Options(
          // Whisper + optional LLM coaching can take a while on first use.
          receiveTimeout: const Duration(seconds: 120),
          sendTimeout: const Duration(seconds: 60),
        ),
      );
      final data = response.data;
      if (data == null) {
        throw SpeechAnalysisUnavailable('Empty response from speech server');
      }
      return SpeechAnalysis.fromJson(data);
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      throw SpeechAnalysisUnavailable(
        'Speech analysis unavailable (${e.type.name}): ${e.message ?? e}',
      );
    }
  }
}
