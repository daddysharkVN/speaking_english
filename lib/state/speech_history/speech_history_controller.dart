import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../di/providers.dart';
import '../../models/speech_attempt.dart';
import '../../repositories/speech_history_store.dart';

class SpeechHistoryState {
  final List<SpeechAttempt> attempts; // newest first
  final bool autoAnalyze;

  const SpeechHistoryState({this.attempts = const [], this.autoAnalyze = true});

  List<SpeechAttempt> byContentId(String contentId) =>
      attempts.where((a) => a.contentId == contentId).toList();

  List<SpeechAttempt> byTopicKey(String topicKey) =>
      attempts.where((a) => a.topicKey == topicKey).toList();

  SpeechAttempt? latestForContent(String contentId) {
    for (final attempt in attempts) {
      if (attempt.contentId == contentId &&
          attempt.status == SpeechAttemptStatus.done) {
        return attempt;
      }
    }
    return null;
  }

  SpeechHistoryState copyWith({
    List<SpeechAttempt>? attempts,
    bool? autoAnalyze,
  }) => SpeechHistoryState(
    attempts: attempts ?? this.attempts,
    autoAnalyze: autoAnalyze ?? this.autoAnalyze,
  );
}

/// Owns the persisted attempt history (local JSON file) and the
/// auto-analyze preference. All mutations write through to disk before
/// updating memory state.
class SpeechHistoryController extends AsyncNotifier<SpeechHistoryState> {
  SpeechHistoryStore get _store => ref.read(speechHistoryStoreProvider);

  @override
  Future<SpeechHistoryState> build() async {
    final data = await _store.load();
    return SpeechHistoryState(
      attempts: data.attempts,
      autoAnalyze: data.autoAnalyze,
    );
  }

  Future<void> _persist(SpeechHistoryState next) async {
    state = AsyncData(next);
    await _store.save(
      SpeechHistoryData(autoAnalyze: next.autoAnalyze, attempts: next.attempts),
    );
  }

  Future<SpeechAttempt> beginAttempt({
    required String contentId,
    required String contentType,
    required String topicKey,
    required String expectedText,
    required String audioFileName,
    required int durationSeconds,
  }) async {
    final attempt = SpeechAttempt(
      id: 'att_${DateTime.now().millisecondsSinceEpoch}_${contentId.hashCode.abs()}',
      contentId: contentId,
      contentType: contentType,
      topicKey: topicKey,
      expectedText: expectedText,
      audioFileName: audioFileName,
      durationSeconds: durationSeconds,
      createdAt: DateTime.now(),
    );
    final current = state.value ?? const SpeechHistoryState();
    await _persist(current.copyWith(attempts: [attempt, ...current.attempts]));
    return attempt;
  }

  Future<void> completeAttempt(
    String attemptId,
    SpeechAnalysis analysis,
  ) async {
    await _update(
      attemptId,
      status: SpeechAttemptStatus.done,
      analysis: analysis,
    );
  }

  Future<void> failAttempt(String attemptId) async {
    await _update(attemptId, status: SpeechAttemptStatus.failed);
  }

  Future<void> markAnalyzing(String attemptId) async {
    await _update(attemptId, status: SpeechAttemptStatus.pending);
    // Pending covers both queued and in-flight; the UI shows a spinner
    // while SpeechState.isAnalyzing is true for the live attempt.
  }

  Future<void> _update(
    String attemptId, {
    required SpeechAttemptStatus status,
    SpeechAnalysis? analysis,
  }) async {
    final current = state.value;
    if (current == null) return;
    final updated = [
      for (final a in current.attempts)
        if (a.id == attemptId)
          a.copyWith(status: status, analysis: analysis)
        else
          a,
    ];
    await _persist(current.copyWith(attempts: updated));
  }

  Future<void> setAutoAnalyze(bool value) async {
    final current = state.value ?? const SpeechHistoryState();
    await _persist(current.copyWith(autoAnalyze: value));
  }
}

final speechHistoryProvider =
    AsyncNotifierProvider<SpeechHistoryController, SpeechHistoryState>(
      SpeechHistoryController.new,
    );
