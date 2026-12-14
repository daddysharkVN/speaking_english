import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class AudioRecorderService {
  final AudioRecorder _recorder = AudioRecorder();

  Future<bool> hasPermission() async {
    return await _recorder.hasPermission();
  }

  /// Records into `<app documents>/recordings/<fileName>.m4a`.
  ///
  /// A stable, caller-chosen [fileName] (e.g. the talk slug) makes each new
  /// take overwrite the previous practice recording for that talk instead
  /// of accumulating timestamped temp files. Without one, a timestamped
  /// name is used.
  Future<String> startRecording({String? fileName}) async {
    if (!await hasPermission()) {
      throw Exception('Microphone permission not granted');
    }

    final baseDir = await getApplicationDocumentsDirectory();
    final dir = Directory('${baseDir.path}/recordings');
    if (!await dir.exists()) await dir.create(recursive: true);

    final safeName = (fileName == null || fileName.isEmpty)
        ? 'speech_${DateTime.now().millisecondsSinceEpoch}'
        : fileName.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final filePath = '${dir.path}/$safeName.m4a';

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
      ),
      path: filePath,
    );

    return filePath;
  }

  /// Directory practice recordings live in (used to rebuild full paths
  /// for persisted attempts after an app restart).
  Future<Directory> recordingsDir() async {
    final baseDir = await getApplicationDocumentsDirectory();
    final dir = Directory('${baseDir.path}/recordings');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<String?> stopRecording() async {
    return await _recorder.stop();
  }

  Future<void> deleteRecording(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best effort: a leftover practice file is harmless.
    }
  }

  void dispose() {
    _recorder.dispose();
  }
}
