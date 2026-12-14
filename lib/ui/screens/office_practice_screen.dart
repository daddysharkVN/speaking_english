import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/office_dialogue_service.dart';
import '../../state/office/office_controller.dart';
import '../../state/speech/speech_controller.dart';
import '../../state/speech_history/speech_history_controller.dart';
import '../widgets/progress_chart.dart';

/// Office conversation practice (Engineering / Chip Design / AI /
/// Computer Science, B1+). The script is AI-generated on the server
/// (seeded locally when offline); Regenerate creates a fresh script.
/// Each turn can be played as reference audio and recorded by the user;
/// recordings auto-analyze against the turn text and feed the per-topic
/// progress chart from the shared speech history.
class OfficePracticeScreen extends ConsumerWidget {
  const OfficePracticeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(officeControllerProvider);
    final controller = ref.read(officeControllerProvider.notifier);
    final dialogue = state.dialogue;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Office Speaking Practice'),
        actions: [
          IconButton(
            tooltip: 'Regenerate dialogue',
            onPressed: state.isGenerating ? null : controller.regenerate,
            icon: state.isGenerating
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.casino_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final topic in officeTopics)
                ChoiceChip(
                  label: Text(topic),
                  selected: state.topic == topic,
                  onSelected: (_) => controller.generate(topic),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final level in const ['B1', 'B2'])
                ChoiceChip(
                  label: Text(level),
                  selected: state.level == level,
                  onSelected: (_) =>
                      controller.generate(state.topic, level: level),
                ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: state.isGenerating ? null : controller.regenerate,
            icon: const Icon(Icons.refresh),
            label: Text(
              state.isGenerating ? 'Generating…' : 'Regenerate dialogue',
            ),
          ),
          if (state.error != null) ...[
            const SizedBox(height: 12),
            Text(
              'Error: ${state.error}',
              style: const TextStyle(color: Colors.red),
            ),
          ],
          if (dialogue != null) ...[
            const SizedBox(height: 20),
            Text(dialogue.title, style: Theme.of(context).textTheme.titleLarge),
            Text(
              '${dialogue.topic} • Level ${dialogue.level} • source: ${dialogue.source}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            for (final (index, turn) in dialogue.turns.indexed)
              _TurnTile(
                dialogueId: dialogue.id,
                topic: dialogue.topic,
                index: index,
                speaker: turn.speaker,
                text: turn.text,
              ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Key vocabulary',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    for (final v in dialogue.vocabulary)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(v.term),
                        subtitle: Text(v.definition),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            _TopicProgress(topic: dialogue.topic),
          ] else if (state.isGenerating)
            const Padding(
              padding: EdgeInsets.only(top: 48),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }
}

class _TurnTile extends ConsumerWidget {
  final String dialogueId;
  final String topic;
  final int index;
  final String speaker;
  final String text;

  const _TurnTile({
    required this.dialogueId,
    required this.topic,
    required this.index,
    required this.speaker,
    required this.text,
  });

  String get _turnContentId => '${dialogueId}_turn_$index';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(speechControllerProvider.notifier);
    final (isRecordingThis, isAnalyzing) = ref.watch(
      speechControllerProvider.select(
        (s) => (
          s.isRecording && s.activeContentId == _turnContentId,
          s.isAnalyzing,
        ),
      ),
    );
    final latest = ref.watch(
      speechHistoryProvider.select(
        (h) => h.value?.latestForContent(_turnContentId),
      ),
    );
    final isLeft = index.isEven;

    final bubble = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.82,
      ),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isLeft
            ? Theme.of(context).colorScheme.primaryContainer
            : Colors.grey.shade200,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(speaker, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(text),
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton.icon(
                onPressed: () => controller.playReference(text),
                icon: const Icon(Icons.play_arrow, size: 18),
                label: const Text('Listen'),
              ),
              isRecordingThis
                  ? TextButton.icon(
                      onPressed: controller.stopRecording,
                      icon: const Icon(Icons.stop, size: 18),
                      label: const Text('Stop'),
                    )
                  : TextButton.icon(
                      onPressed: isAnalyzing
                          ? null
                          : () => controller.startRecording(
                              fileName: _turnContentId,
                              expectedText: text,
                              contentId: _turnContentId,
                              contentType: 'dialogue',
                              topicKey: topic,
                            ),
                      icon: const Icon(Icons.mic, size: 18),
                      label: const Text('Record mine'),
                    ),
              if (latest != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Chip(
                    label: Text(
                      '${latest.analysis?.pronunciationScore?.round() ?? '—'} • ${latest.analysis?.cefr ?? ''}',
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: isLeft ? Alignment.centerLeft : Alignment.centerRight,
        child: bubble,
      ),
    );
  }
}

class _TopicProgress extends ConsumerWidget {
  final String topic;
  const _TopicProgress({required this.topic});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attempts =
        ref.watch(speechHistoryProvider).value?.byTopicKey(topic) ?? const [];
    if (attempts.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Your progress — $topic',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const ProgressLegend(),
              ],
            ),
            const SizedBox(height: 8),
            ProgressChart(attempts: attempts),
          ],
        ),
      ),
    );
  }
}
