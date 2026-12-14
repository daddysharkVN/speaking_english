import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../models/lesson.dart';
import '../../state/lessons/lesson_controller.dart';

class LessonScreen extends ConsumerWidget {
  final String lessonId;
  const LessonScreen({super.key, required this.lessonId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lessonAsync = ref.watch(lessonByIdProvider(lessonId));

    return lessonAsync.when(
      data: (lesson) => LessonView(lesson: lesson),
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        body: Center(child: Text('Error: $e')),
      ),
    );
  }
}

class LessonView extends StatelessWidget {
  final Lesson lesson;
  const LessonView({super.key, required this.lesson});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(lesson.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Chip(label: Text('Level: ${lesson.difficulty.toUpperCase()}')),
          const SizedBox(height: 12),
          Text('Summary', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(lesson.summary),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              lesson.excerpt,
              style: const TextStyle(fontStyle: FontStyle.italic),
            ),
          ),
          const SizedBox(height: 20),
          Text('Key Vocabulary', style: Theme.of(context).textTheme.titleMedium),
          ...lesson.vocabulary.map(
            (v) => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${v.word} (${v.level})'),
              subtitle: Text(v.definition),
            ),
          ),
          const SizedBox(height: 20),
          Text('Speaking Prompts', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...lesson.speakingPrompts.map(
            (prompt) => Card(
              child: ListTile(
                title: Text(prompt),
                trailing: IconButton(
                  icon: const Icon(Icons.mic),
                  onPressed: () => context.push(
                    '/speech?prompt=${Uri.encodeComponent(prompt)}',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

