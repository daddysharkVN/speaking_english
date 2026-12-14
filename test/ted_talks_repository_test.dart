import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ted_speaking_app/models/ted_talk.dart';
import 'package:ted_speaking_app/repositories/ted_talks_repository.dart';
import 'package:ted_speaking_app/services/ted_talks_service.dart';

class _FakeService extends TedTalksService {
  int calls = 0;
  Object? errorToThrow;
  List<TedTalk> candidates = [];

  @override
  Future<List<TedTalk>> fetchCandidates({
    required DateTime windowStart,
    int pageSize = 50,
    int maxPages = 8,
  }) async {
    calls++;
    final error = errorToThrow;
    if (error != null) throw error;
    return candidates;
  }
}

TedTalk _talk(String slug, DateTime publishedAt) => TedTalk(
  id: slug,
  tedId: slug,
  title: 'Talk $slug',
  speaker: 'Speaker',
  publishedAt: publishedAt,
  summary: 'Summary $slug',
  url: 'https://www.ted.com/talks/$slug',
);

void main() {
  late Directory tempDir;
  late TedTalksCacheStore cache;
  late _FakeService service;
  late TedTalksRepository repo;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ted_cache_test_');
    cache = TedTalksCacheStore(directoryProvider: () async => tempDir);
    service = _FakeService();
    repo = TedTalksRepository(
      service,
      cache,
      seedLoader: () async => TedTalksResult(
        talks: [_talk('seed_talk', DateTime.utc(2026, 12, 1))],
        fetchedAt: DateTime.utc(2026, 12, 1),
        source: TedTalksSource.seed,
      ),
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test(
    'fresh cache is served without network; stale cache falls back offline',
    () async {
      final now = DateTime.now();
      final networkTalk = _talk(
        'fresh_talk',
        now.subtract(const Duration(days: 1)),
      );
      service.candidates = [networkTalk];

      final first = await repo.getTalks();
      expect(first.source, TedTalksSource.network);
      expect(service.calls, 1);

      // Second call within TTL: no extra network fetch.
      final second = await repo.getTalks();
      expect(second.source, TedTalksSource.cache);
      expect(service.calls, 1);

      // Force refresh while offline: stale cache wins over the error.
      service.errorToThrow = StateError('offline');
      final third = await repo.getTalks(forceRefresh: true);
      expect(third.source, TedTalksSource.cache);
      expect(third.talks.single.id, 'fresh_talk');
    },
  );

  test('seed is used when there is no cache and network fails', () async {
    service.errorToThrow = StateError('offline');

    final result = await repo.getTalks(forceRefresh: true);

    expect(result.source, TedTalksSource.seed);
    expect(result.talks.single.id, 'seed_talk');
  });

  test('cache store round-trips talks and fetchedAt', () async {
    final talk = _talk('round_trip', DateTime.utc(2026, 12, 5, 10));
    await cache.write([talk], DateTime.utc(2026, 12, 14));

    final read = await cache.read();

    expect(read, isNotNull);
    expect(read!.talks.single, talk);
    expect(read.fetchedAt, DateTime.utc(2026, 12, 14));
    expect(read.isFreshAt(DateTime.utc(2026, 12, 14, 12)), isTrue);
    expect(read.isFreshAt(DateTime.utc(2026, 12, 16)), isFalse);
  });
}
