import 'dart:math';

import 'package:dio/dio.dart';

import '../api/endpoints.dart';
import '../models/office_dialogue.dart';

const List<String> officeTopics = [
  'Engineering',
  'Chip Design',
  'AI Technology',
  'Computer Science',
];

class _Scenario {
  final List<String> roles;
  final List<String> projects;
  final List<String> issues;
  final List<String> tools;
  final List<(String, String)> vocab;
  const _Scenario(
    this.roles,
    this.projects,
    this.issues,
    this.tools,
    this.vocab,
  );
}

const Map<String, _Scenario> _scenarios = {
  'Engineering': _Scenario(
    ['Alex (Team Lead)', 'Jordan (Software Engineer)'],
    [
      'the mobile app release',
      'the payment service migration',
      'the realtime sync feature',
    ],
    [
      'a flaky integration test',
      'a memory leak in the background worker',
      'a slow database query',
    ],
    ['the CI pipeline', 'the staging environment', 'the monitoring dashboard'],
    [
      ('standup', 'A short daily team meeting to share progress and blockers.'),
      ('code review', 'A colleague checks your code before it is merged.'),
      ('rollback', 'Undoing a deployment to restore the previous version.'),
      ('blocker', 'Something that stops you from finishing your work.'),
    ],
  ),
  'Chip Design': _Scenario(
    ['Priya (Design Lead)', 'Marcus (RTL Engineer)'],
    [
      'the next-gen SoC tape-out',
      'the low-power SRAM redesign',
      'the AI accelerator block',
    ],
    [
      'a timing violation at 2.5 GHz',
      'clock domain crossing metastability',
      'an area over-budget cell',
    ],
    ['the STA report', 'the synthesis flow', 'the verification regression'],
    [
      ('tape-out', 'Sending the final chip design to fabrication.'),
      ('timing closure', 'Making sure every path meets its clock deadline.'),
      ('metastability', 'An unstable state when async signals are sampled.'),
      ('utilization', 'How much of the die area your design occupies.'),
    ],
  ),
  'AI Technology': _Scenario(
    ['Sofia (ML Engineer)', 'Daniel (Product Manager)'],
    [
      'the on-device summarization model',
      'the recommendation refresh',
      'the coding assistant pilot',
    ],
    [
      'inference latency on mid-range phones',
      'hallucinated citations in the demo',
      'dataset drift after the holidays',
    ],
    ['the evaluation harness', 'the A/B test setup', 'the model registry'],
    [
      ('inference', 'Running a trained model to get predictions.'),
      ('fine-tuning', 'Training a model further on your own data.'),
      ('latency', 'How long a request takes to return a result.'),
      ('hallucination', 'When a model confidently outputs wrong facts.'),
    ],
  ),
  'Computer Science': _Scenario(
    ['Emma (Senior Engineer)', 'Liam (Engineer)'],
    [
      'the distributed cache layer',
      'the log pipeline redesign',
      'the search indexing job',
    ],
    [
      'hot partitions in the cluster',
      'an O(n^2) deduplication loop',
      'stale reads after failover',
    ],
    ['the load balancer', 'the write-ahead log', 'the profiler'],
    [
      ('throughput', 'How much work a system completes per second.'),
      (
        'idempotency',
        'Running an operation twice has the same effect as once.',
      ),
      ('sharding', 'Splitting data across multiple servers.'),
      ('consistency', 'Every reader sees the same latest data.'),
    ],
  ),
};

/// Deterministic local dialogue generator (offline fallback when the AI
/// server / Groq is unavailable). Same seed ⇒ same script, so Regenerate
/// with a fresh seed always produces a new combination of project,
/// issue, tool and day.
OfficeDialogue buildSeedOfficeDialogue(String topic, String level, int seed) {
  final scenario = _scenarios[topic] ?? _scenarios['Engineering']!;
  final rng = Random(seed);
  String pick(List<String> xs) => xs[rng.nextInt(xs.length)];
  final project = pick(scenario.projects);
  final issue = pick(scenario.issues);
  final tool = pick(scenario.tools);
  final day = pick(const [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
  ]);
  final lead = scenario.roles[0];
  final other = scenario.roles[1];

  final lines = <(String, String)>[
    (
      lead,
      'Morning, thanks for joining. Today I want to focus on $project and where we stand.',
    ),
    (
      other,
      'Sure. The main thing on my mind is $issue, and it is starting to affect our schedule.',
    ),
    (
      lead,
      "Let's dig into that. Have you checked $tool yet to see how widespread the problem is?",
    ),
    (
      other,
      'I have. The dashboards look fine in staging, but production behaves differently under load.',
    ),
    (
      lead,
      'That pattern usually points to a configuration gap. What would you need to reproduce it safely?',
    ),
    (
      other,
      'A realistic traffic replay would help, plus two hours of uninterrupted focus this week.',
    ),
    (
      lead,
      'Okay, I will protect your time on $day. Update me after the replay, and we will decide together.',
    ),
    (
      other,
      'Perfect. I will post a short summary in the channel and flag any risk to the deadline early.',
    ),
  ];

  return OfficeDialogue(
    id: '${topic.hashCode.abs()}_${seed.abs()}',
    topic: topic,
    title: '$topic: ${project[0].toUpperCase()}${project.substring(1)}',
    level: level,
    turns: [
      for (final (speaker, text) in lines)
        DialogueTurn(
          speaker: speaker,
          role: speaker.contains('(')
              ? speaker.split('(').last.replaceAll(')', '')
              : speaker,
          text: text,
        ),
    ],
    vocabulary: [
      for (final (term, definition) in scenario.vocab)
        DialogueVocabulary(term: term, definition: definition),
    ],
    source: 'local-seed',
  );
}

/// Fetches office dialogues from the AI server; falls back to the local
/// seeded generator so the mode works offline and without a Groq key.
class OfficeDialogueService {
  final Dio _dio;
  OfficeDialogueService(this._dio);

  Future<OfficeDialogue> generate(
    String topic, {
    String level = 'B1',
    int seed = 0,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        Endpoints.conversationsGenerate,
        data: {'topic': topic, 'level': level, 'seed': seed},
        cancelToken: cancelToken,
        options: Options(receiveTimeout: const Duration(seconds: 45)),
      );
      final data = response.data;
      if (data != null) {
        final dialogue = OfficeDialogue.fromJson(data);
        if (dialogue.turns.isNotEmpty) return dialogue;
      }
      throw StateError('Empty dialogue from server');
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      return buildSeedOfficeDialogue(topic, level, seed);
    } catch (_) {
      return buildSeedOfficeDialogue(topic, level, seed);
    }
  }
}
