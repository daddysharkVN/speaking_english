import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../di/providers.dart';
import '../../models/lesson.dart';

final dailyLessonProvider = FutureProvider<Lesson>((ref) async {
  return ref.watch(lessonsRepoProvider).getDailyLesson('u001');
});

final lessonByIdProvider =
    FutureProvider.autoDispose.family<Lesson, String>((ref, lessonId) async {
  return ref.watch(lessonsRepoProvider).getLesson(lessonId);
});

