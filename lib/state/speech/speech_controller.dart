import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/audio_recorder_service.dart';
import '../../audio/audio_uploader.dart';
import '../../audio/reference_tts_service.dart';
import '../../audio/user_audio_player_service.dart';
import '../../di/providers.dart';

class SpeechState {
  final bool isRecording;
  final bool isAnalyzing;
  final bool isReferencePlaying;
  final bool isUserPlaying;
  final Map<String, dynamic>? result;
  final String? error;

  /// File path of the latest completed recording, kept so the user can
  /// play it back and compare with the reference sample.
  final String? recordedPath;

  /// Reference-playback speed multiplier (0.75x, 1.0x, ...).
  final double referenceRate;

  /// Whole seconds of the current/last recording.
  final int recordingSeconds;

  SpeechState({
    this.isRecording = false,
    this.isAnalyzing = false,
    this.isReferencePlaying = false,
    this.isUserPlaying = false,
    this.result,
    this.error,
    this.recordedPath,
    this.referenceRate = 1.0,
    this.recordingSeconds = 0,
  });

  bool get hasRecording => recordedPath != null;

  SpeechState copyWith({
    bool? isRecording,
    bool? isAnalyzing,
    bool? isReferencePlaying,
    bool? isUserPlaying,
    Map<String, dynamic>? result,
    String? error,
    String? recordedPath,
    double? referenceRate,
    int? recordingSeconds,
    bool clearResult = false,
    bool clearError = false,
    bool clearRecordedPath = false,
  }) {
    return SpeechState(
      isRecording: isRecording ?? this.isRecording,
      isAnalyzing: isAnalyzing ?? this.isAnalyzing,
      isReferencePlaying: isReferencePlaying ?? this.isReferencePlaying,
      isUserPlaying: isUserPlaying ?? this.isUserPlaying,
      result: clearResult ? null : (result ?? this.result),
      error: clearError ? null : (error ?? this.error),
      recordedPath: clearRecordedPath
          ? null
          : (recordedPath ?? this.recordedPath),
      referenceRate: referenceRate ?? this.referenceRate,
      recordingSeconds: recordingSeconds ?? this.recordingSeconds,
    );
  }
}

/// Practice controller shared by the free-speaking screen and the TED
/// practice screen.
///
/// Audio is strictly mutually exclusive: starting the reference TTS stops
/// user playback, starting a recording stops both, and starting user
/// playback stops the TTS. All owned services are released via
/// `ref.onDispose` (wired in each service provider).
class SpeechController extends Notifier<SpeechState> {
  late final AudioRecorderService _recorder;
  late final ReferenceTtsService _tts;
  late final UserAudioPlayerService _player;
  final AudioUploader _uploader = AudioUploader();

  Timer? _recordTimer;
  String? _referenceText;
  bool _disposed = false;

  @override
  SpeechState build() {
    _recorder = ref.read(audioRecorderServiceProvider);
    _tts = ref.read(referenceTtsServiceProvider);
    _player = ref.read(userAudioPlayerServiceProvider);

    _tts.onComplete = _onReferenceFinished;
    _tts.onError = _onReferenceFinished;
    _tts.onCancel = _onReferenceFinished;
    _player.onComplete = () {
      if (!_disposed) state = state.copyWith(isUserPlaying: false);
    };

    ref.onDispose(() {
      _disposed = true;
      _recordTimer?.cancel();
      _tts.onComplete = null;
      _tts.onError = null;
      _tts.onCancel = null;
      _player.onComplete = null;
      // The audio services themselves are disposed by their providers
      // (see di/providers.dart), avoiding double-dispose at teardown.
    });

    return SpeechState();
  }

  void _onReferenceFinished() {
    if (!_disposed && state.isReferencePlaying) {
      state = state.copyWith(isReferencePlaying: false);
    }
  }

  bool get _isRecording => state.isRecording;

  Future<void> _stopReference() async {
    await _tts.stop();
    if (!_disposed && state.isReferencePlaying) {
      state = state.copyWith(isReferencePlaying: false);
    }
  }

  Future<void> _stopUserPlayback() async {
    await _player.stop();
    if (!_disposed && state.isUserPlaying) {
      state = state.copyWith(isUserPlaying: false);
    }
  }

  Future<void> _stopAllAudio() async {
    await _stopReference();
    await _stopUserPlayback();
  }

  // --- Reference (sample) playback -------------------------------------

  Future<void> playReference(String text) async {
    try {
      await _stopUserPlayback();
      _referenceText = text;
      state = state.copyWith(isReferencePlaying: true, clearError: true);
      await _tts.speak(text, speed: state.referenceRate);
    } catch (e) {
      state = state.copyWith(isReferencePlaying: false, error: e.toString());
    }
  }

  Future<void> pauseReference() async {
    await _tts.pause();
    if (!_disposed) state = state.copyWith(isReferencePlaying: false);
  }

  Future<void> setReferenceRate(double rate) async {
    final wasPlaying = state.isReferencePlaying;
    final text = _referenceText;
    state = state.copyWith(referenceRate: rate);
    if (wasPlaying && text != null) {
      // flutter_tts cannot retime mid-utterance; restart at the new rate.
      await _tts.stop();
      await _tts.speak(text, speed: rate);
    }
  }

  // --- Recording ---------------------------------------------------------

  Future<void> startRecording({String? fileName}) async {
    try {
      await _stopAllAudio();
      if (_isRecording) return;
      await _recorder.startRecording(fileName: fileName);
      state = state.copyWith(
        isRecording: true,
        recordingSeconds: 0,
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

  /// Stops recording and keeps the file for playback. Does not analyze.
  Future<String?> stopRecording() async {
    _recordTimer?.cancel();
    _recordTimer = null;
    try {
      final path = await _recorder.stopRecording();
      state = state.copyWith(isRecording: false, recordedPath: path);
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
    state = state.copyWith(clearRecordedPath: true, recordingSeconds: 0);
  }

  // --- User playback -----------------------------------------------------

  Future<void> playUserRecording() async {
    final path = state.recordedPath;
    if (path == null || _isRecording) return;
    try {
      await _stopReference();
      state = state.copyWith(isUserPlaying: true, clearError: true);
      await _player.playFile(path);
    } catch (e) {
      state = state.copyWith(isUserPlaying: false, error: e.toString());
    }
  }

  Future<void> pauseUserPlayback() async {
    await _player.pause();
    if (!_disposed) state = state.copyWith(isUserPlaying: false);
  }

  // --- Analysis (existing backend flow) ----------------------------------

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
    try {
      await _stopAllAudio();
      state = state.copyWith(isAnalyzing: true, clearError: true);
      final formData = await _uploader.buildFormData(path);
      final analysis = await ref
          .read(speechRepoProvider)
          .analyzeAudio(formData);
      if (!_disposed) {
        state = state.copyWith(isAnalyzing: false, result: analysis);
      }
    } catch (e) {
      if (!_disposed) {
        state = state.copyWith(isAnalyzing: false, error: e.toString());
      }
    }
  }
}

final speechControllerProvider =
    NotifierProvider<SpeechController, SpeechState>(SpeechController.new);
