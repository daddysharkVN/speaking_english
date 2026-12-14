/// Result of analyzing one user recording on the AI server.
///
/// Scores are nullable: without an expected text (free practice) there is
/// no similarity-based pronunciation estimate, and the UI must show that
/// honestly instead of a fabricated number.
class SpeechAnalysis {
  final String transcription;
  final double? pronunciationScore;
  final double? fluencyScore;
  final String? cefr;
  final String feedback;
  final List<SpeechCorrection> corrections;
  final double? durationSeconds;

  const SpeechAnalysis({
    required this.transcription,
    this.pronunciationScore,
    this.fluencyScore,
    this.cefr,
    this.feedback = '',
    this.corrections = const [],
    this.durationSeconds,
  });

  factory SpeechAnalysis.fromJson(Map<String, dynamic> json) {
    double? toDouble(dynamic v) => v is num ? v.toDouble() : null;
    return SpeechAnalysis(
      transcription: (json['transcription'] as String?) ?? '',
      pronunciationScore: toDouble(
        json['pronunciationScore'] ?? json['pronunciation_score'],
      ),
      fluencyScore: toDouble(json['fluencyScore'] ?? json['fluency_score']),
      cefr: json['cefr'] as String?,
      feedback: (json['feedback'] as String?) ?? '',
      corrections: (json['corrections'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SpeechCorrection.fromJson)
          .toList(),
      durationSeconds: toDouble(json['durationSeconds']),
    );
  }

  /// Legacy map shape consumed by the original SpeechScreen result card.
  Map<String, dynamic> toLegacyMap() => {
    'transcription': transcription,
    'pronunciation_score': pronunciationScore?.round() ?? '—',
    'fluency_score': fluencyScore?.round() ?? '—',
    'cefr': cefr ?? '—',
    'feedback': feedback,
  };
}

class SpeechCorrection {
  final String original;
  final String correction;
  final String explanation;

  const SpeechCorrection({
    required this.original,
    required this.correction,
    required this.explanation,
  });

  factory SpeechCorrection.fromJson(Map<String, dynamic> json) =>
      SpeechCorrection(
        original: (json['original'] as String?) ?? '',
        correction: (json['correction'] as String?) ?? '',
        explanation: (json['explanation'] as String?) ?? '',
      );

  Map<String, dynamic> toJson() => {
    'original': original,
    'correction': correction,
    'explanation': explanation,
  };
}

enum SpeechAttemptStatus { pending, done, failed }

/// One persisted practice attempt: a recording plus its analysis state.
///
/// Stored in the local speech-history JSON file so scores survive
/// restarts and failed analyses can be retried later.
class SpeechAttempt {
  final String id;
  final String contentId;
  final String contentType; // 'ted' | 'dialogue' | 'free'
  final String topicKey;
  final String expectedText;
  final String audioFileName;
  final int durationSeconds;
  final DateTime createdAt;
  final SpeechAttemptStatus status;
  final SpeechAnalysis? analysis;

  const SpeechAttempt({
    required this.id,
    required this.contentId,
    required this.contentType,
    required this.topicKey,
    required this.expectedText,
    required this.audioFileName,
    required this.durationSeconds,
    required this.createdAt,
    this.status = SpeechAttemptStatus.pending,
    this.analysis,
  });

  SpeechAttempt copyWith({
    SpeechAttemptStatus? status,
    SpeechAnalysis? analysis,
  }) {
    return SpeechAttempt(
      id: id,
      contentId: contentId,
      contentType: contentType,
      topicKey: topicKey,
      expectedText: expectedText,
      audioFileName: audioFileName,
      durationSeconds: durationSeconds,
      createdAt: createdAt,
      status: status ?? this.status,
      analysis: analysis ?? this.analysis,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'contentId': contentId,
    'contentType': contentType,
    'topicKey': topicKey,
    'expectedText': expectedText,
    'audioFileName': audioFileName,
    'durationSeconds': durationSeconds,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'status': status.name,
    if (analysis != null)
      'analysis': {
        'transcription': analysis!.transcription,
        'pronunciationScore': analysis!.pronunciationScore,
        'fluencyScore': analysis!.fluencyScore,
        'cefr': analysis!.cefr,
        'feedback': analysis!.feedback,
        'corrections': analysis!.corrections.map((c) => c.toJson()).toList(),
        'durationSeconds': analysis!.durationSeconds,
      },
  };

  factory SpeechAttempt.fromJson(Map<String, dynamic> json) {
    final statusName = json['status'] as String? ?? 'pending';
    final status = SpeechAttemptStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => SpeechAttemptStatus.pending,
    );
    final rawAnalysis = json['analysis'];
    return SpeechAttempt(
      id: (json['id'] as String?) ?? '',
      contentId: (json['contentId'] as String?) ?? '',
      contentType: (json['contentType'] as String?) ?? 'free',
      topicKey: (json['topicKey'] as String?) ?? '',
      expectedText: (json['expectedText'] as String?) ?? '',
      audioFileName: (json['audioFileName'] as String?) ?? '',
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      status: status,
      analysis: rawAnalysis is Map<String, dynamic>
          ? SpeechAnalysis.fromJson(rawAnalysis)
          : null,
    );
  }
}
