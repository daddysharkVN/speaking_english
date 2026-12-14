import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/audio_recorder_service.dart';
import '../../audio/reference_audio_service.dart';
import '../../audio/reference_tts_service.dart';
import '../../di/providers.dart';
import '../../models/speech_attempt.dart';
import '../speech_history/speech_history_controller.dart';

class SpeechState {
  final bool isRecording;
  final bool isAnalyzing;
  final bool isReferencePlaying;
  final bool isReferenceLoading;
  final bool isUserPlaying;
  final Map<String, dynamic>? result;
  final String? error;

  /// File path of the latest completed recording (kept for playback).
  final String? recordedPath;

  /// Reference-playback speed multiplier (0.75x, 1.0x, ...).
  final double referenceRate;

  /// Kokoro voice for server reference audio.
  final String referenceVoice;

  /// Whole seconds of the current/last recording.
  final int recordingSeconds;

  /// Content the current recording belongs to (talk slug / dialogue turn).
  final String? activeContentId;

  /// Persisted preference: analyze automatically after each recording.
  final bool autoAnalyze;

  SpeechState({
    this.isRecording = false,
    this.isAnalyzing = false,
    this.isReferencePlaying = false,
    this.isReferenceLoading = false,
    this.isUserPlaying = false,
    this.result,
    this.error,
    this.recordedPath,
    this.referenceRate = 1.0,
    this.referenceVoice = 'af_heart',
    this.recordingSeconds = 0,
    this.activeContentId,
    this.autoAnalyze = true,
  });

  bool get hasRecording => recordedPath != null;

  SpeechState copyWith({
    bool? isRecording,
    bool? isAnalyzing,
    bool? isReferencePlaying,
    bool? isReferenceLoading,
    bool? isUserPlaying,
    Map<String, dynamic>? result,
    String? error,
    String? recordedPath,
    double? referenceRate,
    String? referenceVoice,
    int? recordingSeconds,
    String? activeContentId,
    bool? autoAnalyze,
    bool clearResult = false,
    bool clearError = false,
    bool clearRecordedPath = false,
    bool clearActiveContentId = false,
  }) {
    return SpeechState(
      isRecording: isRecording ?? this.isRecording,
      isAnalyzing: isAnalyzing ?? this.isAnalyzing,
      isReferencePlaying: isReferencePlaying ?? this.isReferencePlaying,
      isReferenceLoading: isReferenceLoading ?? this.isReferenceLoading,
      isUserPlaying: isUserPlaying ?? this.isUserPlaying,
      result: clearResult ? null : (result ?? this.result),
      error: clearError ? null : (error ?? this.error),
      recordedPath: clearRecordedPath
          ? null
          : (recordedPath ?? this.recordedPath),
      referenceRate: referenceRate ?? this.referenceRate,
      referenceVoice: referenceVoice ?? this.referenceVoice,
      recordingSeconds: recordingSeconds ?? this.recordingSeconds,
      activeContentId: clearActiveContentId
          ? null
          : (activeContentId ?? this.activeContentId),
      autoAnalyze: autoAnalyze ?? this.autoAnalyze,
    );
  }
}

/// Practice controller shared by the TED practice screen, the office
/// dialogue screen and the legacy free-speaking screen.
///
/// Audio is strictly mutually exclusive (reference TTS vs recorder vs
/// user playback). Reference audio is produced by the Kokoro server
/// engine with automatic fallback to device TTS. When [SpeechState.autoAnalyze]
/// is on, stopping a recording with a known expected text starts server
/// analysis in the background and persists the attempt + score to local
/// history; playback of the recording is never blocked by analysis.
class SpeechController extends Notifier<SpeechState> {
  late final AudioRecorderService _recorder;
  late final ReferenceAudioService _primaryEngine; // Kokoro (server)
  late final ReferenceTtsService _fallbackEngine; // device TTS
  late ReferenceAudioService _activeEngine;

  Timer? _recordTimer;
  bool _disposed = false;

  // Reference queue (whole summary = 1 item; dialogue "play all" = N items).
  List<String> _referenceQueue = const [];
  int _referenceIndex = 0;

  // Context of the current/last recording, set by startRecording.
  String _expectedText = '';
  String _contentId = '';
  String _contentType = 'free';
  String _topicKey = '';

  @override
  SpeechState build() {
    _recorder = ref.read(audioRecorderServiceProvider);
    _primaryEngine = ref.read(kokoroReferenceAudioServiceProvider);
    _fallbackEngine = ref.read(referenceTtsServiceProvider);
    _activeEngine = _primaryEngine;
    final player = ref.read(userAudioPlayerServiceProvider);

    for (final engine in [_primaryEngine, _fallbackEngine]) {
      engine.onComplete = _onReferenceFinished;
      engine.onError = _onReferenceFinished;
    }
    player.onComplete = () {
      if (!_disposed) state = state.copyWith(isUserPlaying: false);
    };

    // Keep the toggle in sync with the persisted history preference.
    ref.listen(speechHistoryProvider, (_, next) {
      final value = next.value?.autoAnalyze;
      if (value != null && !_disposed && value != state.autoAnalyze) {
        state = state.copyWith(autoAnalyze: value);
      }
    });

    ref.onDispose(() {
      _disposed = true;
      _recordTimer?.cancel();
      _referenceQueue = const [];
      for (final engine in [_primaryEngine, _fallbackEngine]) {
        engine.onComplete = null;
        engine.onError = null;
      }
      player.onComplete = null;
      // Engines/recorder/player are disposed by their own providers.
    });

    return SpeechState(
      autoAnalyze: ref.read(speechHistoryProvider).value?.autoAnalyze ?? true,
    );
  }

  // --- Reference playback ------------------------------------------------

  Future<void> playReference(String text) => playReferenceSequence([text]);

  Future<void> playReferenceSequence(List<String> texts) async {
    if (texts.isEmpty) return;
    await _stopUserPlayback();
    _referenceQueue = texts;
    _referenceIndex = 0;
    await _playCurrentReference();
  }

  Future<void> _playCurrentReference() async {
    if (_referenceIndex >= _referenceQueue.length) {
      state = state.copyWith(
        isReferencePlaying: false,
        isReferenceLoading: false,
      );
      return;
    }
    final text = _referenceQueue[_referenceIndex];
    state = state.copyWith(
      isReferencePlaying: true,
      isReferenceLoading: true,
      clearError: true,
    );
    try {
      _activeEngine = _primaryEngine;
      await _primaryEngine.speak(
        text,
        rate: state.referenceRate,
        voice: state.referenceVoice,
      );
    } catch (_) {
      try {
        _activeEngine = _fallbackEngine;
        await _fallbackEngine.speak(
          text,
          rate: state.referenceRate,
          voice: state.referenceVoice,
        );
      } catch (e) {
        if (!_disposed) {
          state = state.copyWith(
            isReferencePlaying: false,
            isReferenceLoading: false,
            error: e.toString(),
          );
        }
        _referenceQueue = const [];
        return;
      }
    }
    if (!_disposed) state = state.copyWith(isReferenceLoading: false);
  }

  void _onReferenceFinished() {
    if (_disposed) return;
    if (_referenceIndex + 1 < _referenceQueue.length) {
      _referenceIndex++;
      unawaited(_playCurrentReference());
    } else {
      _referenceQueue = const [];
      _referenceIndex = 0;
      state = state.copyWith(
        isReferencePlaying: false,
        isReferenceLoading: false,
      );
    }
  }

  Future<void> pauseReference() async {
    _referenceQueue = const [];
    _referenceIndex = 0;
    await _activeEngine.pause();
    if (!_disposed) {
      state = state.copyWith(
        isReferencePlaying: false,
        isReferenceLoading: false,
      );
    }
  }

  Future<void> stopReference() async {
    _referenceQueue = const [];
    _referenceIndex = 0;
    await _primaryEngine.stop();
    await _fallbackEngine.stop();
    if (!_disposed) {
      state = state.copyWith(
        isReferencePlaying: false,
        isReferenceLoading: false,
      );
    }
  }

  Future<void> setReferenceRate(double rate) async {
    state = state.copyWith(referenceRate: rate);
    if (state.isReferencePlaying) {
      await _activeEngine.setRate(rate);
    }
  }

  Future<void> setReferenceVoice(String voice) async {
    state = state.copyWith(referenceVoice: voice);
    if (state.isReferencePlaying && _referenceIndex < _referenceQueue.length) {
      // Restart the current item with the new voice (queue preserved).
      await _primaryEngine.stop();
      await _fallbackEngine.stop();
      await _playCurrentReference();
    }
  }

  // --- Recording -----------------------------------------------------------

  Future<void> startRecording({
    String? fileName,
    String expectedText = '',
    String contentId = '',
    String contentType = 'free',
    String topicKey = '',
  }) async {
    try {
      await _stopAllAudio();
      if (state.isRecording) return;
      _expectedText = expectedText;
      _contentId = contentId;
      _contentType = contentType;
      _topicKey = topicKey;
      await _recorder.startRecording(fileName: fileName);
      state = state.copyWith(
        isRecording: true,
        recordingSeconds: 0,
        activeContentId: contentId.isEmpty ? null : contentId,
        clearError: true,
        clearResult: true,
      );
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!_disposed && state.isRecording) {
          state = state.copyWith(recordingSeconds: state.recordingSeconds + 1);
        }
      });
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  /// Stops recording, keeps the file for playback, and — when
  /// auto-analyze is on and an expected text is known — starts background
  /// analysis without blocking the caller.
  Future<String?> stopRecording() async {
    _recordTimer?.cancel();
    _recordTimer = null;
    try {
      final path = await _recorder.stopRecording();
      state = state.copyWith(isRecording: false, recordedPath: path);
      if (path != null && state.autoAnalyze && _contentId.isNotEmpty) {
        unawaited(_analyzeInBackground(path));
      }
      return path;
    } catch (e) {
      state = state.copyWith(isRecording: false, error: e.toString());
      return null;
    }
  }

  Future<void> deleteRecording() async {
    await _stopUserPlayback();
    final path = state.recordedPath;
    if (path != null) await _recorder.deleteRecording(path);
    state = state.copyWith(
      clearRecordedPath: true,
      clearActiveContentId: true,
      recordingSeconds: 0,
    );
  }

  // --- User playback ---------------------------------------------------------

  Future<void> playUserRecording() async {
    final path = state.recordedPath;
    if (path == null || state.isRecording) return;
    try {
      await stopReference();
      state = state.copyWith(isUserPlaying: true, clearError: true);
      await ref.read(userAudioPlayerServiceProvider).playFile(path);
    } catch (e) {
      state = state.copyWith(isUserPlaying: false, error: e.toString());
    }
  }

  Future<void> pauseUserPlayback() async {
    await ref.read(userAudioPlayerServiceProvider).pause();
    if (!_disposed) state = state.copyWith(isUserPlaying: false);
  }

  Future<void> _stopUserPlayback() async {
    await ref.read(userAudioPlayerServiceProvider).stop();
    if (!_disposed && state.isUserPlaying) {
      state = state.copyWith(isUserPlaying: false);
    }
  }

  Future<void> _stopAllAudio() async {
    await stopReference();
    await _stopUserPlayback();
  }

  // --- Analysis + history ------------------------------------------------------

  Future<void> setAutoAnalyze(bool value) async {
    state = state.copyWith(autoAnalyze: value);
    await ref.read(speechHistoryProvider.notifier).setAutoAnalyze(value);
  }

  Future<void> stopAndAnalyze() async {
    if (state.isRecording) await stopRecording();
    await analyzeCurrentRecording();
  }

  Future<void> analyzeCurrentRecording() async {
    final path = state.recordedPath;
    if (path == null) {
      state = state.copyWith(error: 'No audio recorded');
      return;
    }
    await _runAnalysis(
      filePath: path,
      expectedText: _expectedText,
      contentId: _contentId.isEmpty ? 'free_speaking' : _contentId,
      contentType: _contentId.isEmpty ? 'free' : _contentType,
      topicKey: _topicKey.isEmpty ? 'free' : _topicKey,
      durationSeconds: state.recordingSeconds,
    );
  }

  /// Retries a previously failed/pending attempt (e.g. after the server
  /// comes back). The attempt row is updated in place, not duplicated.
  Future<void> retryAttempt(String attemptId) async {
    final attempts =
        ref.read(speechHistoryProvider).value?.attempts ?? const [];
    SpeechAttempt? attempt;
    for (final a in attempts) {
      if (a.id == attemptId) attempt = a;
    }
    if (attempt == null) return;
    final dir = await _recorder.recordingsDir();
    final path = '${dir.path}/${attempt.audioFileName}';
    final file = await _fileExists(path);
    if (!file) {
      state = state.copyWith(error: 'Recording file no longer exists');
      return;
    }
    await _runAnalysis(
      filePath: path,
      expectedText: attempt.expectedText,
      contentId: attempt.contentId,
      contentType: attempt.contentType,
      topicKey: attempt.topicKey,
      durationSeconds: attempt.durationSeconds,
      existingAttemptId: attempt.id,
    );
  }

  Future<bool> _fileExists(String path) async {
    try {
      return await File(path).exists();
    } catch (_) {
      return false;
    }
  }

  Future<void> _analyzeInBackground(String path) async {
    await _runAnalysis(
      filePath: path,
      expectedText: _expectedText,
      contentId: _contentId,
      contentType: _contentType,
      topicKey: _topicKey,
      durationSeconds: state.recordingSeconds,
    );
  }

  Future<void> _runAnalysis({
    required String filePath,
    required String expectedText,
    required String contentId,
    required String contentType,
    required String topicKey,
    required int durationSeconds,
    String? existingAttemptId,
  }) async {
    if (state.isAnalyzing || _disposed) return;
    await _stopAllAudio();
    final history = ref.read(speechHistoryProvider.notifier);
    final attemptId =
        existingAttemptId ??
        (await history.beginAttempt(
          contentId: contentId,
          contentType: contentType,
          topicKey: topicKey,
          expectedText: expectedText,
          audioFileName: filePath.split('/').last,
          durationSeconds: durationSeconds,
        )).id;
    state = state.copyWith(isAnalyzing: true, clearError: true);
    try {
      final analysis = await ref
          .read(speechRepoProvider)
          .analyzeRecording(
            filePath,
            expectedText: expectedText,
            contentId: contentId,
            contentType: contentType,
            topicKey: topicKey,
          );
      await history.completeAttempt(attemptId, analysis);
      if (!_disposed) {
        state = state.copyWith(
          isAnalyzing: false,
          result: analysis.toLegacyMap(),
        );
      }
    } catch (e) {
      await history.failAttempt(attemptId);
      if (!_disposed) {
        state = state.copyWith(isAnalyzing: false, error: e.toString());
      }
    }
  }
}

final speechControllerProvider =
    NotifierProvider<SpeechController, SpeechState>(SpeechController.new);
