import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../models/ted_talk.dart';

/// GraphQL query over TED's public `videos` root field with cursor
/// pagination (`first`/`after`, `channel: ALL`, newest first).
///
/// This is the same operation the ted.com talk index uses; it returns the
/// talk `description` used as the speaking-practice passage, so no
/// per-talk detail page fetch is needed.
const String tedVideosQuery = '''
query videos(\$first: Int, \$after: String) {
  videos(first: \$first, after: \$after, channel: ALL, isPublished: true) {
    edges {
      cursor
      node {
        id
        slug
        title
        description
        presenterDisplayName
        canonicalUrl
        publishedAt
        primaryImageSet { url aspectRatioName }
        topics { nodes { name } }
      }
    }
    pageInfo { endCursor hasNextPage }
  }
}
''';

/// Start (inclusive, UTC) of the [months]-month window ending at [nowUtc].
DateTime windowStartFor(DateTime nowUtc, {int months = 6}) =>
    DateTime.utc(nowUtc.year, nowUtc.month - (months - 1), 1);

String _monthKeyOf(DateTime utc) =>
    '${utc.year}-${utc.month.toString().padLeft(2, '0')}';

/// Parses raw GraphQL page bodies into TED talks.
///
/// Top-level so it can run in an isolate via [compute]. Dedupes by slug
/// (first/newest occurrence wins) and sorts newest-first.
List<TedTalk> parseTedTalksPages(List<String> bodies) {
  final bySlug = <String, TedTalk>{};
  for (final body in bodies) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) continue;
    final data = decoded['data'];
    if (data is! Map<String, dynamic>) continue;
    final videos = data['videos'];
    if (videos is! Map<String, dynamic>) continue;
    final edges = videos['edges'];
    if (edges is! List) continue;
    for (final edge in edges) {
      if (edge is! Map<String, dynamic>) continue;
      final node = edge['node'];
      if (node is! Map<String, dynamic>) continue;
      final talk = _tedTalkFromNode(node);
      if (talk == null) continue;
      bySlug.putIfAbsent(talk.id, () => talk);
    }
  }
  final talks = bySlug.values.toList()
    ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
  return talks;
}

TedTalk? _tedTalkFromNode(Map<String, dynamic> node) {
  final slug = node['slug'] as String?;
  final title = node['title'] as String?;
  final publishedRaw = node['publishedAt'] as String?;
  if (slug == null || slug.isEmpty || title == null || title.isEmpty) {
    return null;
  }
  final publishedAt = publishedRaw != null
      ? DateTime.tryParse(publishedRaw)
      : null;
  if (publishedAt == null) return null;
  final description = (node['description'] as String?)?.trim() ?? '';
  if (description.isEmpty) return null;

  String? thumbnailUrl;
  final images = node['primaryImageSet'];
  if (images is List && images.isNotEmpty) {
    final preferred = images.cast<Map<String, dynamic>>().firstWhere(
      (img) => img['aspectRatioName'] == '2x1',
      orElse: () => images.first as Map<String, dynamic>,
    );
    thumbnailUrl = preferred['url'] as String?;
  }

  final topicsNode = node['topics'];
  final topics = <String>[];
  if (topicsNode is Map<String, dynamic>) {
    final nodes = topicsNode['nodes'];
    if (nodes is List) {
      for (final t in nodes) {
        if (t is Map<String, dynamic> && t['name'] is String) {
          topics.add(t['name'] as String);
        }
      }
    }
  }

  return TedTalk(
    id: slug,
    tedId: (node['id'] as String?) ?? '',
    title: title,
    speaker: (node['presenterDisplayName'] as String?) ?? 'TED Speaker',
    publishedAt: publishedAt,
    summary: description.replaceAll(RegExp(r'\s+'), ' '),
    url: (node['canonicalUrl'] as String?) ?? 'https://www.ted.com/talks/$slug',
    thumbnailUrl: thumbnailUrl,
    topics: topics,
  );
}

/// Selects up to [total] talks: up to [perMonth] newest per calendar month
/// in the last [months] months (UTC), then fills any shortfall with the
/// newest remaining talks — first excess talks inside the window, then
/// older ones. Duplicates (by slug) are removed.
///
/// Months with fewer than [perMonth] fresh talks (e.g. the current,
/// incomplete month) therefore still reach [total] overall while never
/// repeating a talk.
List<TedTalk> selectSixtyTalks(
  List<TedTalk> candidates,
  DateTime now, {
  int months = 6,
  int perMonth = 10,
  int total = 60,
}) {
  final nowUtc = now.toUtc();
  final sorted = [...candidates]
    ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));

  final seen = <String>{};
  final deduped = <TedTalk>[];
  for (final talk in sorted) {
    if (talk.id.isEmpty || !seen.add(talk.id)) continue;
    deduped.add(talk);
  }

  final selected = <TedTalk>[];
  final used = <String>{};

  for (var i = 0; i < months; i++) {
    final monthStart = DateTime.utc(nowUtc.year, nowUtc.month - i, 1);
    final key = _monthKeyOf(monthStart);
    var taken = 0;
    for (final talk in deduped) {
      if (taken >= perMonth) break;
      if (talk.monthKey == key && used.add(talk.id)) {
        selected.add(talk);
        taken++;
      }
    }
  }

  // Fill: newest remaining talks first (both in-window excess and, if the
  // window itself is short, talks older than the window).
  for (final talk in deduped) {
    if (selected.length >= total) break;
    if (used.add(talk.id)) selected.add(talk);
  }

  selected.sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
  return selected.length > total ? selected.sublist(0, total) : selected;
}

/// Fetches newest TED talks directly from ted.com GraphQL.
class TedTalksService {
  final Dio _dio;

  TedTalksService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: 'https://gql.ted.com',
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              headers: const {
                'Content-Type': 'application/json',
                'User-Agent': 'ted_speaking_app/1.0 (Flutter)',
              },
            ),
          );

  /// Pages newest-first until the window starting at [windowStart] is
  /// covered (or a safety cap of [maxPages] pages is hit).
  Future<List<TedTalk>> fetchCandidates({
    required DateTime windowStart,
    int pageSize = 50,
    int maxPages = 8,
  }) async {
    final bodies = <String>[];
    String? after;
    for (var page = 0; page < maxPages; page++) {
      final response = await _dio.post<Map<String, dynamic>>(
        '/graphql',
        data: {
          'operationName': 'videos',
          'variables': {'first': pageSize, 'after': after},
          'query': tedVideosQuery,
        },
      );
      final data = response.data;
      if (data == null) break;
      bodies.add(jsonEncode(data));

      final videos =
          (data['data'] as Map<String, dynamic>?)?['videos']
              as Map<String, dynamic>?;
      final pageInfo = videos?['pageInfo'] as Map<String, dynamic>?;
      final hasNext = pageInfo?['hasNextPage'] == true;
      after = pageInfo?['endCursor'] as String?;

      if (!hasNext || after == null) break;
      final oldest = _oldestPublishedOnPage(videos);
      if (oldest != null && oldest.isBefore(windowStart)) break;
    }
    return compute(parseTedTalksPages, bodies);
  }

  DateTime? _oldestPublishedOnPage(Map<String, dynamic>? videos) {
    final edges = videos?['edges'];
    if (edges is! List || edges.isEmpty) return null;
    DateTime? oldest;
    for (final edge in edges) {
      if (edge is! Map<String, dynamic>) continue;
      final node = edge['node'] as Map<String, dynamic>?;
      final raw = node?['publishedAt'] as String?;
      final parsed = raw != null ? DateTime.tryParse(raw) : null;
      if (parsed != null && (oldest == null || parsed.isBefore(oldest))) {
        oldest = parsed;
      }
    }
    return oldest;
  }
}
