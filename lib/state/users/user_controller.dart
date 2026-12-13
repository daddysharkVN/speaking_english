import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../di/providers.dart';
import '../../models/progress.dart';
import '../../models/user.dart';

final userProfileProvider = FutureProvider<UserProfile>((ref) async {
  return ref.watch(usersRepoProvider).getUser('u001');
});

final userProgressProvider = FutureProvider<UserProgress>((ref) async {
  return ref.watch(usersRepoProvider).getProgress('u001');
});

