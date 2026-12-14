import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

/// Unified reference-audio engine used by every practice screen.
///
/// Implementations: [KokoroReferenceAudioService] (AI server) and the
/// device `ReferenceTtsService` (flutter_tts) as offline fallback.
abstract class ReferenceAudioService {
  void Function()? onComplete;
  void Function()? onError;

  Future<void> speak(
    String text, {
    double rate = 1.0,
    String voice = 'af_heart',
  });
  Future<void> pause();
  Future<void> stop();
  Future<void> setRate(double rate);
  Future<void> dispose();
}

/// Voices offered by the Discute/Kokoro server (`server/main.py`).
const List<String> kokoroVoices = [
  'af_heart',
  'af_bella',
  'am_fenrir',
  'bf_emma',
  'bm_fable',
];

/// Stable FNV-1a hash (Dart's [String.hashCode] is not stable across runs,
/// so it cannot be used for on-disk cache keys).
String stableHashHex(String input) {
  var hash = 0xcbf29ce4;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// Reference speech from the Kokoro TTS server: downloads the wav once,
/// caches it on disk by text+voice, then plays it locally. Speed changes
/// are applied by the player, so only the 1.0x rendering is cached.
class KokoroReferenceAudioService implements ReferenceAudioService {
  final Dio _dio;
  final AudioPlayer _player = AudioPlayer();

  StreamSubscription<void>? _completeSubscription;
  bool _initialized = false;
  CancelToken? _downloadToken;
  double _rate = 1.0;

  @override
  void Function()? onComplete;
  @override
  void Function()? onError;

  KokoroReferenceAudioService(this._dio);

  void _ensureInitialized() {
    if (_initialized) return;
    _completeSubscription = _player.onPlayerComplete.listen((_) {
      onComplete?.call();
    });
    _initialized = true;
  }

  Future<File> _cacheFileFor(String text, String voice) async {
    final baseDir = await getApplicationDocumentsDirectory();
    final dir = Directory('${baseDir.path}/reference_audio');
    if (!await dir.exists()) await dir.create(recursive: true);
    final key = stableHashHex('$voice|$text');
    return File('${dir.path}/$key.wav');
  }

  Future<File> _downloadWav(String text, String voice) async {
    final file = await _cacheFileFor(text, voice);
    if (await file.exists() && await file.length() > 0) return file;
    _downloadToken?.cancel('superseded');
    final token = _downloadToken = CancelToken();
    final response = await _dio.post<List<int>>(
      '/tts',
      data: {'text': text, 'voice': voice, 'speed': 1.0},
      cancelToken: token,
      options: Options(
        responseType: ResponseType.bytes,
        receiveTimeout: const Duration(seconds: 120),
        sendTimeout: const Duration(seconds: 30),
      ),
    );
    final bytes = response.data;
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Empty TTS audio from server');
    }
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
    return file;
  }

  @override
  Future<void> speak(
    String text, {
    double rate = 1.0,
    String voice = 'af_heart',
  }) async {
    _ensureInitialized();
    _rate = rate;
    final file = await _downloadWav(text, voice);
    await _player.setPlaybackRate(rate);
    await _player.play(DeviceFileSource(file.path));
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    _downloadToken?.cancel('stopped');
    _downloadToken = null;
    await _player.stop();
  }

  @override
  Future<void> setRate(double rate) async {
    _rate = rate;
    await _player.setPlaybackRate(rate);
  }

  double get currentRate => _rate;

  @override
  Future<void> dispose() async {
    _downloadToken?.cancel('disposed');
    await _completeSubscription?.cancel();
    _completeSubscription = null;
    _initialized = false;
    await _player.dispose();
  }
}
