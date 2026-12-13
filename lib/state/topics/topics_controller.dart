import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../di/providers.dart';
import '../../models/topic.dart';

final topicsProvider = FutureProvider<List<Topic>>((ref) async {
  return ref.watch(topicsRepoProvider).getTopics();
});

