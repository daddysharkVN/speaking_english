/// A single TED Talk normalized from ted.com GraphQL (`videos` query).
///
/// [summary] is the talk `description` from TED: 2–3 sentences, used as the
/// reading passage for TTS reference playback and user recording practice.
class TedTalk {
  /// TED slug, e.g. `tushrik_fredericks_how_i_found_a_home_on_the_dance_floor`.
  /// Unique within TED; used as the dedupe key and stable local id.
  final String id;
  final String tedId;
  final String title;
  final String speaker;
  final DateTime publishedAt;
  final String summary;
  final String url;
  final String? thumbnailUrl;
  final List<String> topics;

  const TedTalk({
    required this.id,
    required this.tedId,
    required this.title,
    required this.speaker,
    required this.publishedAt,
    required this.summary,
    required this.url,
    this.thumbnailUrl,
    this.topics = const [],
  });

  /// `YYYY-MM` in UTC (TED publishes in GMT), used for month grouping.
  String get monthKey {
    final utc = publishedAt.toUtc();
    final month = utc.month.toString().padLeft(2, '0');
    return '${utc.year}-$month';
  }

  factory TedTalk.fromJson(Map<String, dynamic> json) {
    final publishedRaw = json['publishedAt'];
    return TedTalk(
      id: (json['id'] as String?) ?? '',
      tedId: (json['tedId'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'TED Talk',
      speaker: (json['speaker'] as String?) ?? 'TED Speaker',
      publishedAt: publishedRaw is String
          ? DateTime.tryParse(publishedRaw) ??
                DateTime.fromMillisecondsSinceEpoch(0)
          : DateTime.fromMillisecondsSinceEpoch(0),
      summary: ((json['summary'] as String?) ?? '').trim(),
      url: (json['url'] as String?) ?? '',
      thumbnailUrl: json['thumbnailUrl'] as String?,
      topics: List<String>.from(json['topics'] as List? ?? const []),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'tedId': tedId,
    'title': title,
    'speaker': speaker,
    'publishedAt': publishedAt.toUtc().toIso8601String(),
    'summary': summary,
    'url': url,
    'thumbnailUrl': thumbnailUrl,
    'topics': topics,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TedTalk &&
          other.id == id &&
          other.tedId == tedId &&
          other.title == title &&
          other.speaker == speaker &&
          other.publishedAt == publishedAt &&
          other.summary == summary &&
          other.url == url &&
          other.thumbnailUrl == thumbnailUrl;

  @override
  int get hashCode => Object.hash(
    id,
    tedId,
    title,
    speaker,
    publishedAt,
    summary,
    url,
    thumbnailUrl,
  );
}
