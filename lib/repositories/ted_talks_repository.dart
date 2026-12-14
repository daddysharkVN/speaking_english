import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../models/ted_talk.dart';
import '../services/ted_talks_service.dart';

enum TedTalksSource { network, cache, seed }

class TedTalksResult {
  final List<TedTalk> talks;
  final DateTime? fetchedAt;
  final TedTalksSource source;

  const TedTalksResult({
    required this.talks,
    required this.fetchedAt,
    required this.source,
  });

  bool isFreshAt(DateTime now, {Duration ttl = TedTalksRepository.cacheTtl}) =>
      fetchedAt != null &&
      now.difference(fetchedAt!).abs() < ttl &&
      !now.isBefore(fetchedAt!);

  bool isStaleAt(DateTime now, {Duration ttl = TedTalksRepository.cacheTtl}) =>
      !isFreshAt(now, ttl: ttl);
}

/// Local JSON file cache for the selected TED talks.
///
/// Stored in the application documents directory as
/// `ted_talks_cache_v1.json`: `{schemaVersion, fetchedAt, talks[]}`.
/// Writes go to a temp file first and are renamed into place so a crash
/// mid-write cannot corrupt the previous cache.
class TedTalksCacheStore {
  static const int schemaVersion = 1;

  final Future<Directory> Function() _directoryProvider;
  Directory? _resolvedDir;

  TedTalksCacheStore({Future<Directory> Function()? directoryProvider})
    : _directoryProvider =
          directoryProvider ?? getApplicationDocumentsDirectory;

  Future<Directory> get _dir async =>
      _resolvedDir ??= await _directoryProvider();

  Future<File> get _file async =>
      File('${(await _dir).path}/ted_talks_cache_v1.json');

  Future<TedTalksResult?> read() async {
    try {
      final file = await _file;
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['schemaVersion'] != schemaVersion) return null;
      final rawTalks = decoded['talks'];
      if (rawTalks is! List || rawTalks.isEmpty) return null;
      final talks =
          rawTalks
              .whereType<Map<String, dynamic>>()
              .map(TedTalk.fromJson)
              .where((t) => t.id.isNotEmpty && t.summary.isNotEmpty)
              .toList()
            ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
      if (talks.isEmpty) return null;
      final fetchedAt = DateTime.tryParse(
        decoded['fetchedAt'] as String? ?? '',
      );
      return TedTalksResult(
        talks: talks,
        fetchedAt: fetchedAt,
        source: TedTalksSource.cache,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> write(List<TedTalk> talks, DateTime fetchedAt) async {
    final dir = await _dir;
    if (!await dir.exists()) await dir.create(recursive: true);
    final payload = jsonEncode({
      'schemaVersion': schemaVersion,
      'fetchedAt': fetchedAt.toUtc().toIso8601String(),
      'talks': talks.map((t) => t.toJson()).toList(),
    });
    final tmp = File('${dir.path}/ted_talks_cache_v1.json.tmp');
    await tmp.writeAsString(payload, flush: true);
    await tmp.rename('${dir.path}/ted_talks_cache_v1.json');
  }
}

typedef TedSeedLoader = Future<TedTalksResult> Function();

Future<TedTalksResult> loadBundledSeed() async {
  final raw = await rootBundle.loadString('assets/ted_talks_seed.json');
  final decoded = jsonDecode(raw);
  final List<dynamic> rawTalks;
  DateTime? fetchedAt;
  if (decoded is Map<String, dynamic>) {
    rawTalks = (decoded['talks'] as List?) ?? const [];
    fetchedAt = DateTime.tryParse(decoded['fetchedAt'] as String? ?? '');
  } else if (decoded is List) {
    rawTalks = decoded;
  } else {
    rawTalks = const [];
  }
  final talks =
      rawTalks
          .whereType<Map<String, dynamic>>()
          .map(TedTalk.fromJson)
          .where((t) => t.id.isNotEmpty && t.summary.isNotEmpty)
          .toList()
        ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
  return TedTalksResult(
    talks: talks,
    fetchedAt: fetchedAt,
    source: TedTalksSource.seed,
  );
}

/// Cache-first repository: fresh cache (24h) is served instantly, stale
/// cache is returned by [readCache] while callers refresh in the
/// background, and any cache/seed beats an error.
class TedTalksRepository {
  static const Duration cacheTtl = Duration(hours: 24);

  final TedTalksService _service;
  final TedTalksCacheStore _cache;
  final TedSeedLoader _seedLoader;

  TedTalksRepository(this._service, this._cache, {TedSeedLoader? seedLoader})
    : _seedLoader = seedLoader ?? loadBundledSeed;

  Future<TedTalksResult?> readCache() => _cache.read();

  /// Returns fresh cache, refreshed network data, or — when offline —
  /// stale cache, then the bundled seed. Throws only when all fail and
  /// even the seed is empty/unreadable.
  Future<TedTalksResult> getTalks({bool forceRefresh = false}) async {
    final now = DateTime.now();
    final cached = await _cache.read();
    if (!forceRefresh &&
        cached != null &&
        cached.isFreshAt(now, ttl: cacheTtl)) {
      return cached;
    }
    try {
      final windowStart = windowStartFor(now.toUtc());
      final candidates = await _service.fetchCandidates(
        windowStart: windowStart,
      );
      final selected = selectSixtyTalks(candidates, now);
      if (selected.isEmpty) throw StateError('TED returned no talks');
      await _cache.write(selected, now);
      return TedTalksResult(
        talks: selected,
        fetchedAt: now,
        source: TedTalksSource.network,
      );
    } catch (_) {
      if (cached != null) return cached;
      final seed = await _seedLoader();
      if (seed.talks.isNotEmpty) return seed;
      rethrow;
    }
  }
}
