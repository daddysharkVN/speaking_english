import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../state/speech/speech_controller.dart';

class SpeechScreen extends ConsumerWidget {
  final String prompt;
  const SpeechScreen({super.key, required this.prompt});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final speechState = ref.watch(speechControllerProvider);
    final controller = ref.read(speechControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Speaking Practice')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'PROMPT',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    Text(prompt, style: Theme.of(context).textTheme.titleMedium),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Icon(
              speechState.isRecording ? Icons.graphic_eq : Icons.mic,
              size: 64,
              color: speechState.isRecording ? Colors.red : Colors.grey,
            ),
            const SizedBox(height: 16),
            if (!speechState.isRecording)
              FilledButton.icon(
                onPressed: speechState.isAnalyzing
                    ? null
                    : () => controller.startRecording(),
                icon: const Icon(Icons.mic),
                label: const Text('Start Recording'),
              )
            else
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () => controller.stopAndAnalyze(),
                icon: const Icon(Icons.stop),
                label: const Text('Stop & Analyze'),
              ),
            const SizedBox(height: 24),
            if (speechState.isAnalyzing) const CircularProgressIndicator(),
            if (speechState.error != null)
              Text('Error: ${speechState.error}',
                  style: const TextStyle(color: Colors.red)),
            if (speechState.result != null)
              Expanded(
                child: Card(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        'CEFR Estimate: ${speechState.result!['cefr']}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Pronunciation: ${speechState.result!['pronunciation_score']}%  |  Fluency: ${speechState.result!['fluency_score']}%',
                      ),
                      const Divider(height: 24),
                      const Text('Transcription:',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      Text(speechState.result!['transcription'] ?? ''),
                      const SizedBox(height: 12),
                      const Text('AI Feedback:',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      Text(speechState.result!['feedback'] ?? ''),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

