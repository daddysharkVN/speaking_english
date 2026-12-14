import 'dart:ui';

import 'package:flutter_tts/flutter_tts.dart';

import 'reference_audio_service.dart';

/// Device TTS (flutter_tts) — offline fallback engine when the Kokoro
/// server is unreachable. Kept behind the same [ReferenceAudioService]
/// surface as the server engine so the controller can swap freely.
class ReferenceTtsService implements ReferenceAudioService {
  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  String? _lastText;

  @override
  VoidCallback? onComplete;
  @override
  VoidCallback? onError;
  VoidCallback? onCancel;

  /// Maps a playback-speed multiplier (0.75x, 1.0x, ...) to the
  /// platform speech-rate range 0.0–1.0, where 0.5 is the default rate.
  static double speechRateForSpeed(double speed) =>
      (speed * 0.5).clamp(0.05, 1.0);

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await _tts.setLanguage('en-US');
    await _tts.setPitch(1.0);
    await _tts.setVolume(1.0);
    _tts.setCompletionHandler(() => onComplete?.call());
    _tts.setErrorHandler((_) => onError?.call());
    _tts.setCancelHandler(() => onCancel?.call());
    _initialized = true;
  }

  @override
  Future<void> speak(
    String text, {
    double rate = 1.0,
    String voice = 'af_heart',
  }) async {
    await _ensureInitialized();
    _lastText = text;
    await _tts.setSpeechRate(speechRateForSpeed(rate));
    await _tts.speak(text);
  }

  /// Pause is supported via the plugin workaround on Android SDK >= 26
  /// and natively on iOS; calling [speak] again resumes the same text.
  @override
  Future<void> pause() async {
    if (!_initialized) return;
    await _tts.pause();
  }

  @override
  Future<void> stop() async {
    if (!_initialized) return;
    await _tts.stop();
  }

  @override
  Future<void> setRate(double rate) async {
    final text = _lastText;
    if (!_initialized || text == null) return;
    // flutter_tts cannot retime mid-utterance; restart at the new rate.
    await _tts.stop();
    await _tts.setSpeechRate(speechRateForSpeed(rate));
    await _tts.speak(text);
  }

  @override
  Future<void> dispose() async {
    await stop();
  }
}
