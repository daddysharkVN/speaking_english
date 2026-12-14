import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../ui/screens/daily_lesson_screen.dart';
import '../ui/screens/home_screen.dart';
import '../ui/screens/lesson_screen.dart';
import '../ui/screens/office_practice_screen.dart';
import '../ui/screens/practice_screen.dart';
import '../ui/screens/speech_screen.dart';
import '../ui/screens/ted_talks_screen.dart';
import '../ui/screens/topics_screen.dart';
import '../ui/screens/user_profile_screen.dart';

final goRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
      GoRoute(path: '/topics', builder: (_, _) => const TopicsScreen()),
      GoRoute(
        path: '/daily-lesson',
        builder: (_, _) => const DailyLessonScreen(),
      ),
      GoRoute(
        path: '/lesson/:lessonId',
        builder: (_, state) =>
            LessonScreen(lessonId: state.pathParameters['lessonId']!),
      ),
      GoRoute(path: '/ted-talks', builder: (_, _) => const TedTalksScreen()),
      GoRoute(
        path: '/practice/:talkId',
        builder: (_, state) =>
            PracticeScreen(talkId: state.pathParameters['talkId']!),
      ),
      GoRoute(
        path: '/office-practice',
        builder: (_, _) => const OfficePracticeScreen(),
      ),
      GoRoute(
        path: '/speech',
        builder: (_, state) => SpeechScreen(
          prompt:
              state.uri.queryParameters['prompt'] ??
              'Summarize the main idea of this TED talk in your own words.',
        ),
      ),
      GoRoute(path: '/profile', builder: (_, _) => const UserProfileScreen()),
    ],
  );
});
