import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ted_speaking_app/models/ted_talk.dart';
import 'package:ted_speaking_app/services/ted_talks_service.dart';
import 'package:ted_speaking_app/state/ted_talks/ted_talks_controller.dart';

TedTalk _talk(String slug, String publishedAt) => TedTalk(
  id: slug,
  tedId: slug,
  title: 'Talk $slug',
  speaker: 'Speaker $slug',
  publishedAt: DateTime.parse(publishedAt),
  summary: 'Summary of $slug.',
  url: 'https://www.ted.com/talks/$slug',
);

void main() {
  group('parseTedTalksPages', () {
    test('parses nodes, dedupes by slug and sorts newest first', () {
      Map<String, dynamic> node(String slug, String date, String desc) => {
        'id': slug,
        'slug': slug,
        'title': 'Title $slug',
        'description': desc,
        'presenterDisplayName': 'Speaker $slug',
        'canonicalUrl': 'https://www.ted.com/talks/$slug',
        'publishedAt': date,
        'primaryImageSet': [
          {'url': 'https://img/$slug-16x9.jpg', 'aspectRatioName': '16x9'},
          {'url': 'https://img/$slug-2x1.jpg', 'aspectRatioName': '2x1'},
        ],
        'topics': {
          'nodes': [
            {'name': 'health'},
          ],
        },
      };
      final page = jsonEncode({
        'data': {
          'videos': {
            'edges': [
              {
                'cursor': '1',
                'node': node(
                  'older_talk',
                  '2026-11-01T10:00:00Z',
                  'Older summary.',
                ),
              },
              {
                'cursor': '2',
                'node': node(
                  'newer_talk',
                  '2026-12-01T10:00:00Z',
                  'Newer  summary.',
                ),
              },
              {
                'cursor': '3',
                'node': node(
                  'newer_talk',
                  '2026-12-01T10:00:00Z',
                  'Duplicate summary.',
                ),
              },
              {
                'cursor': '4',
                'node': node('no_summary', '2026-12-02T10:00:00Z', ''),
              },
            ],
          },
        },
      });

      final talks = parseTedTalksPages([page]);

      expect(talks.map((t) => t.id), ['newer_talk', 'older_talk']);
      expect(talks.first.summary, 'Newer summary.');
      expect(talks.first.thumbnailUrl, 'https://img/newer_talk-2x1.jpg');
      expect(talks.first.speaker, 'Speaker newer_talk');
      expect(talks.first.topics, ['health']);
    });
  });

  group('selectSixtyTalks', () {
    final now = DateTime.utc(2026, 12, 14);

    String iso(DateTime utc) => '${utc.toIso8601String().split('.').first}Z';

    List<TedTalk> decAndNov(int dec, int nov, [int older = 0]) {
      final talks = <TedTalk>[
        for (var i = 0; i < dec; i++)
          _talk(
            'dec_$i',
            iso(DateTime.utc(2026, 12, 10).subtract(Duration(days: i))),
          ),
        for (var i = 0; i < nov; i++)
          _talk(
            'nov_$i',
            iso(DateTime.utc(2026, 11, 20).subtract(Duration(days: i))),
          ),
        for (var i = 0; i < older; i++)
          _talk(
            'jun_$i',
            iso(DateTime.utc(2026, 6, 20).subtract(Duration(days: i))),
          ),
      ];
      return talks;
    }

    test('caps 10 per month and fills shortfall without duplicates', () {
      // Only Dec (3) and Nov (5) inside the window; June is outside it and
      // must be used as fill. Total request: 15 with caps 10/10/15.
      final selected = selectSixtyTalks(
        decAndNov(3, 5, 20),
        now,
        months: 6,
        perMonth: 10,
        total: 15,
      );

      expect(selected, hasLength(15));
      expect(selected.map((t) => t.id).toSet(), hasLength(15));
      expect(selected.where((t) => t.monthKey == '2026-12'), hasLength(3));
      expect(selected.where((t) => t.monthKey == '2026-11'), hasLength(5));
      expect(selected.where((t) => t.monthKey == '2026-06'), hasLength(7));
    });

    test('fills beyond the per-month cap with newest remaining talks', () {
      final selected = selectSixtyTalks(
        decAndNov(25, 25),
        now,
        months: 6,
        perMonth: 10,
        total: 60,
      );

      // 50 unique candidates generated; cap takes 10/month first, then the
      // fill pass adds the newest remaining talks up to the total target.
      expect(selected, hasLength(50));
      expect(selected.map((t) => t.id).toSet(), hasLength(50));
      expect(selected.where((t) => t.monthKey == '2026-12'), hasLength(10));
      // Newest in December first.
      expect(selected.first.id, 'dec_0');
    });
  });

  group('groupTedTalksByMonth', () {
    test('groups newest-first preserving order and labels months', () {
      final talks = [
        _talk('b', '2026-12-02T10:00:00Z'),
        _talk('a', '2026-12-01T10:00:00Z'),
        _talk('c', '2026-11-30T10:00:00Z'),
      ];

      final groups = groupTedTalksByMonth(talks);

      expect(groups.map((g) => g.monthKey), ['2026-12', '2026-11']);
      expect(groups.first.talks.map((t) => t.id), ['b', 'a']);
      expect(tedMonthLabel('2026-12'), 'December 2026');
      expect(tedMonthLabel('bad'), 'bad');
    });
  });
}
