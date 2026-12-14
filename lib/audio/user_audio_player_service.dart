import 'dart:async';
import 'dart:ui';

import 'package:audioplayers/audioplayers.dart';

/// Playback of the user's own practice recordings (local .m4a files).
class UserAudioPlayerService {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<void>? _completeSubscription;
  bool _initialized = false;

  VoidCallback? onComplete;

  void _ensureInitialized() {
    if (_initialized) return;
    _completeSubscription = _player.onPlayerComplete.listen(
      (_) => onComplete?.call(),
    );
    _initialized = true;
  }

  Future<void> playFile(String path, {double rate = 1.0}) async {
    _ensureInitialized();
    await _player.setPlaybackRate(rate);
    await _player.play(DeviceFileSource(path));
  }

  Future<void> pause() => _player.pause();

  Future<void> resume() => _player.resume();

  Future<void> stop() => _player.stop();

  Future<void> dispose() async {
    await _completeSubscription?.cancel();
    _completeSubscription = null;
    _initialized = false;
    await _player.dispose();
  }
}
