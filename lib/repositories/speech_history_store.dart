import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/speech_attempt.dart';

class SpeechHistoryData {
  final bool autoAnalyze;
  final List<SpeechAttempt> attempts;

  const SpeechHistoryData({this.autoAnalyze = true, this.attempts = const []});
}

/// Local persistence for practice attempts + the auto-analyze setting.
///
/// Single JSON file in app documents (`speech_history_v1.json`), written
/// atomically (temp file + rename) like the TED talks cache — no extra
/// storage dependency.
class SpeechHistoryStore {
  static const int schemaVersion = 1;
  static const int maxAttemptsKept = 500;

  final Future<Directory> Function() _directoryProvider;
  Directory? _resolvedDir;

  SpeechHistoryStore({Future<Directory> Function()? directoryProvider})
    : _directoryProvider =
          directoryProvider ?? getApplicationDocumentsDirectory;

  Future<Directory> get _dir async =>
      _resolvedDir ??= await _directoryProvider();

  Future<File> get _file async =>
      File('${(await _dir).path}/speech_history_v1.json');

  Future<SpeechHistoryData> load() async {
    try {
      final file = await _file;
      if (!await file.exists()) return const SpeechHistoryData();
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) {
        return const SpeechHistoryData();
      }
      if (decoded['schemaVersion'] != schemaVersion) {
        return const SpeechHistoryData();
      }
      final raw = decoded['attempts'];
      final attempts = raw is List
          ? raw
                .whereType<Map<String, dynamic>>()
                .map(SpeechAttempt.fromJson)
                .where((a) => a.id.isNotEmpty)
                .toList()
          : <SpeechAttempt>[];
      attempts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return SpeechHistoryData(
        autoAnalyze: decoded['autoAnalyze'] != false,
        attempts: attempts,
      );
    } catch (_) {
      return const SpeechHistoryData();
    }
  }

  Future<void> save(SpeechHistoryData data) async {
    final dir = await _dir;
    if (!await dir.exists()) await dir.create(recursive: true);
    var attempts = data.attempts;
    if (attempts.length > maxAttemptsKept) {
      attempts = attempts.sublist(0, maxAttemptsKept);
    }
    final payload = jsonEncode({
      'schemaVersion': schemaVersion,
      'autoAnalyze': data.autoAnalyze,
      'attempts': attempts.map((a) => a.toJson()).toList(),
    });
    final tmp = File('${dir.path}/speech_history_v1.json.tmp');
    await tmp.writeAsString(payload, flush: true);
    await tmp.rename('${dir.path}/speech_history_v1.json');
  }
}
