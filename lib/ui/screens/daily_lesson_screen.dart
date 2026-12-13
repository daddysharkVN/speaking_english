import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../state/lessons/lesson_controller.dart';
import 'lesson_screen.dart';

class DailyLessonScreen extends ConsumerWidget {
  const DailyLessonScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dailyAsync = ref.watch(dailyLessonProvider);

    return dailyAsync.when(
      data: (lesson) => LessonView(lesson: lesson),
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        body: Center(child: Text('Error loading daily lesson: $e')),
      ),
    );
  }
}

