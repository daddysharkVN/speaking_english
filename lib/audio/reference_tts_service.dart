import 'dart:ui';

import 'package:flutter_tts/flutter_tts.dart';

/// Reference (sample) speech via device TTS.
///
/// Wraps [FlutterTts] behind a small surface so the speech controller can
/// guarantee mutual exclusion with recording/playback. Completion/error/
/// cancel callbacks are forwarded to the controller to reset UI state.
class ReferenceTtsService {
  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;

  VoidCallback? onComplete;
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

  Future<void> speak(String text, {double speed = 1.0}) async {
    await _ensureInitialized();
    await _tts.setSpeechRate(speechRateForSpeed(speed));
    await _tts.speak(text);
  }

  /// Pause is supported via the plugin workaround on Android SDK >= 26
  /// and natively on iOS; calling [speak] again resumes the same text.
  Future<void> pause() async {
    if (!_initialized) return;
    await _tts.pause();
  }

  Future<void> stop() async {
    if (!_initialized) return;
    await _tts.stop();
  }

  Future<void> dispose() async {
    await stop();
  }
}
