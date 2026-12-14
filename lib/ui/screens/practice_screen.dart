import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/reference_audio_service.dart';
import '../../models/speech_attempt.dart';
import '../../models/ted_talk.dart';
import '../../state/speech/speech_controller.dart';
import '../../state/speech_history/speech_history_controller.dart';
import '../../state/ted_talks/ted_talks_controller.dart';
import '../widgets/progress_chart.dart';

/// Speaking practice for one TED Talk: listen to the TTS reference,
/// record yourself reading the summary, play it back, then optionally
/// send it for CEFR analysis.
///
/// Heavy reactive controls are split into small ConsumerWidgets watching
/// only the slice of [SpeechState] they need (via `select`), so the 1s
/// recording timer does not rebuild the whole screen.
class PracticeScreen extends ConsumerWidget {
  final String talkId;
  const PracticeScreen({super.key, required this.talkId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final talk = ref.watch(tedTalkByIdProvider(talkId));
    if (talk == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Speaking Practice')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'This talk is not available. Pull to refresh on the talks list and try again.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    return _PracticeView(talk: talk);
  }
}

class _PracticeView extends StatelessWidget {
  final TedTalk talk;
  const _PracticeView({required this.talk});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Speaking Practice')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(talk.title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            '${talk.speaker} • ${_formatDate(talk.publishedAt)}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          const Text(
            'READ THIS SUMMARY ALOUD',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Text(talk.summary, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 24),
          _ReferenceCard(summary: talk.summary),
          const SizedBox(height: 16),
          _RecordingCard(
            talkId: talk.id,
            expectedText: talk.summary,
            topicKey: talk.topics.isNotEmpty ? talk.topics.first : talk.id,
          ),
          const SizedBox(height: 16),
          const _ResultCard(),
          const SizedBox(height: 16),
          _ProgressSection(talkId: talk.id),
        ],
      ),
    );
  }
}

class _ReferenceCard extends ConsumerWidget {
  final String summary;
  const _ReferenceCard({required this.summary});

  static const _rates = [0.75, 1.0, 1.25, 1.5];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (isPlaying, isLoading, rate, voice) = ref.watch(
      speechControllerProvider.select(
        (s) => (
          s.isReferencePlaying,
          s.isReferenceLoading,
          s.referenceRate,
          s.referenceVoice,
        ),
      ),
    );
    final controller = ref.read(speechControllerProvider.notifier);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Listen to the reference',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: () => isPlaying
                      ? controller.pauseReference()
                      : controller.playReference(summary),
                  icon: isLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(isPlaying ? Icons.pause : Icons.play_arrow),
                  label: Text(
                    isLoading
                        ? 'Generating…'
                        : isPlaying
                        ? 'Pause reference'
                        : 'Play reference',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButton<String>(
                    value: kokoroVoices.contains(voice)
                        ? voice
                        : kokoroVoices.first,
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final v in kokoroVoices)
                        DropdownMenuItem(value: v, child: Text(_voiceLabel(v))),
                    ],
                    onChanged: (v) {
                      if (v != null) controller.setReferenceVoice(v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final r in _rates)
                  ChoiceChip(
                    label: Text('${r}x'),
                    selected: rate == r,
                    onSelected: (_) => controller.setReferenceRate(r),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordingCard extends ConsumerWidget {
  final String talkId;
  final String expectedText;
  final String topicKey;
  const _RecordingCard({
    required this.talkId,
    required this.expectedText,
    required this.topicKey,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (
      isRecording,
      isAnalyzing,
      hasRecording,
      isUserPlaying,
      seconds,
      error,
      autoAnalyze,
    ) = ref.watch(
      speechControllerProvider.select(
        (s) => (
          s.isRecording,
          s.isAnalyzing,
          s.hasRecording,
          s.isUserPlaying,
          s.recordingSeconds,
          s.error,
          s.autoAnalyze,
        ),
      ),
    );
    final controller = ref.read(speechControllerProvider.notifier);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isRecording ? Icons.graphic_eq : Icons.mic,
                  color: isRecording ? Colors.red : null,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Record yourself',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                if (isRecording || seconds > 0) Text(_formatDuration(seconds)),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!isRecording)
                  FilledButton.icon(
                    onPressed: isAnalyzing
                        ? null
                        : () => controller.startRecording(
                            fileName: talkId,
                            expectedText: expectedText,
                            contentId: talkId,
                            contentType: 'ted',
                            topicKey: topicKey,
                          ),
                    icon: const Icon(Icons.mic),
                    label: const Text('Start recording'),
                  )
                else
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.red),
                    onPressed: () => controller.stopRecording(),
                    icon: const Icon(Icons.stop),
                    label: const Text('Stop recording'),
                  ),
                OutlinedButton.icon(
                  onPressed: (!hasRecording || isRecording)
                      ? null
                      : () => isUserPlaying
                            ? controller.pauseUserPlayback()
                            : controller.playUserRecording(),
                  icon: Icon(isUserPlaying ? Icons.pause : Icons.play_arrow),
                  label: Text(isUserPlaying ? 'Pause mine' : 'Play mine'),
                ),
                if (hasRecording && !isRecording)
                  IconButton(
                    tooltip: 'Delete recording',
                    onPressed: controller.deleteRecording,
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: (isAnalyzing || (!hasRecording && !isRecording))
                  ? null
                  : () => isRecording
                        ? controller.stopAndAnalyze()
                        : controller.analyzeCurrentRecording(),
              icon: isAnalyzing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome),
              label: Text(isAnalyzing ? 'Analyzing…' : 'Analyze my speaking'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Auto-analyze after recording'),
              subtitle: const Text(
                'Score and save to your progress history when you stop.',
              ),
              value: autoAnalyze,
              onChanged: controller.setAutoAnalyze,
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text('Error: $error', style: const TextStyle(color: Colors.red)),
            ],
          ],
        ),
      ),
    );
  }
}

class _ResultCard extends ConsumerWidget {
  const _ResultCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(speechControllerProvider.select((s) => s.result));
    if (result == null) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'CEFR Estimate: ${result['cefr']}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Pronunciation: ${result['pronunciation_score']}%  |  Fluency: ${result['fluency_score']}%',
            ),
            const Divider(height: 24),
            const Text(
              'Transcription:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(result['transcription'] as String? ?? ''),
            const SizedBox(height: 12),
            const Text(
              'AI Feedback:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(result['feedback'] as String? ?? ''),
          ],
        ),
      ),
    );
  }
}

class _ProgressSection extends ConsumerWidget {
  final String talkId;
  const _ProgressSection({required this.talkId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attempts =
        ref.watch(speechHistoryProvider).value?.byContentId(talkId) ?? const [];
    if (attempts.isEmpty) return const SizedBox.shrink();
    final controller = ref.read(speechControllerProvider.notifier);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Your progress on this talk',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const ProgressLegend(),
              ],
            ),
            const SizedBox(height: 8),
            ProgressChart(attempts: attempts),
            const Divider(height: 24),
            for (final attempt in attempts.take(3))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  attempt.status == SpeechAttemptStatus.done
                      ? 'Pronunciation ${attempt.analysis?.pronunciationScore?.round() ?? '—'} • Fluency ${attempt.analysis?.fluencyScore?.round() ?? '—'} • ${attempt.analysis?.cefr ?? ''}'
                      : attempt.status == SpeechAttemptStatus.failed
                      ? 'Analysis failed — tap retry'
                      : 'Analyzing…',
                ),
                subtitle: Text(_formatDate(attempt.createdAt)),
                trailing: attempt.status == SpeechAttemptStatus.failed
                    ? IconButton(
                        icon: const Icon(Icons.refresh),
                        tooltip: 'Retry analysis',
                        onPressed: () => controller.retryAttempt(attempt.id),
                      )
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}

String _voiceLabel(String voice) => switch (voice) {
  'af_heart' => 'American Woman 1',
  'af_bella' => 'American Woman 2',
  'am_fenrir' => 'American Man',
  'bf_emma' => 'British Woman',
  'bm_fable' => 'British Man',
  _ => voice,
};

String _formatDuration(int totalSeconds) {
  final minutes = totalSeconds ~/ 60;
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

String _formatDate(DateTime date) {
  final local = date.toLocal();
  final mm = local.month.toString().padLeft(2, '0');
  final dd = local.day.toString().padLeft(2, '0');
  return '$dd/$mm/${local.year}';
}
