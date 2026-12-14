import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ted_speaking_app/audio/reference_audio_service.dart';
import 'package:ted_speaking_app/models/speech_attempt.dart';
import 'package:ted_speaking_app/repositories/speech_history_store.dart';
import 'package:ted_speaking_app/services/office_dialogue_service.dart';

void main() {
  group('SpeechHistoryStore', () {
    late Directory tempDir;
    late SpeechHistoryStore store;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('speech_history_test_');
      store = SpeechHistoryStore(directoryProvider: () async => tempDir);
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('defaults to autoAnalyze on with no attempts', () async {
      final data = await store.load();
      expect(data.autoAnalyze, isTrue);
      expect(data.attempts, isEmpty);
    });

    test('round-trips attempts, analysis and the toggle', () async {
      final attempt = SpeechAttempt(
        id: 'att_1',
        contentId: 'talk_a',
        contentType: 'ted',
        topicKey: 'health',
        expectedText: 'Stay healthy.',
        audioFileName: 'talk_a.m4a',
        durationSeconds: 12,
        createdAt: DateTime.utc(2026, 12, 14, 10),
        status: SpeechAttemptStatus.done,
        analysis: const SpeechAnalysis(
          transcription: 'Stay healthy.',
          pronunciationScore: 92,
          fluencyScore: 81,
          cefr: 'B2',
          feedback: 'Clear pacing.',
        ),
      );
      await store.save(
        SpeechHistoryData(autoAnalyze: false, attempts: [attempt]),
      );

      final loaded = await store.load();
      expect(loaded.autoAnalyze, isFalse);
      expect(loaded.attempts, hasLength(1));
      expect(loaded.attempts.single.contentId, 'talk_a');
      expect(loaded.attempts.single.status, SpeechAttemptStatus.done);
      expect(loaded.attempts.single.analysis?.pronunciationScore, 92);
      expect(loaded.attempts.single.analysis?.cefr, 'B2');
    });
  });

  group('buildSeedOfficeDialogue', () {
    test('is deterministic per seed and varies across seeds', () {
      final a = buildSeedOfficeDialogue('Chip Design', 'B1', 7);
      final b = buildSeedOfficeDialogue('Chip Design', 'B1', 7);
      final c = buildSeedOfficeDialogue('Chip Design', 'B1', 8);
      expect(a.turns.map((t) => t.text), b.turns.map((t) => t.text));
      expect(a.turns.map((t) => t.text), isNot(c.turns.map((t) => t.text)));
    });

    test('covers all topics with alternating turns and vocabulary', () {
      for (final topic in officeTopics) {
        final dialogue = buildSeedOfficeDialogue(topic, 'B2', 3);
        expect(dialogue.topic, topic);
        expect(dialogue.turns.length, greaterThanOrEqualTo(6));
        expect(dialogue.vocabulary, isNotEmpty);
        expect(dialogue.turns.first.speaker, isNot(dialogue.turns[1].speaker));
      }
    });
  });

  group('stableHashHex', () {
    test('is stable and input-sensitive', () {
      expect(stableHashHex('af_heart|hello'), stableHashHex('af_heart|hello'));
      expect(
        stableHashHex('af_heart|hello'),
        isNot(stableHashHex('af_bella|hello')),
      );
      expect(stableHashHex('x'), hasLength(8));
    });
  });
}
