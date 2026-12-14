import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;

import '../../di/providers.dart';
import '../../models/ted_talk.dart';
import '../../repositories/ted_talks_repository.dart';

class TedMonthGroup {
  final String monthKey; // YYYY-MM (UTC)
  final List<TedTalk> talks;
  const TedMonthGroup({required this.monthKey, required this.talks});
}

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String tedMonthLabel(String monthKey) {
  final parts = monthKey.split('-');
  if (parts.length != 2) return monthKey;
  final month = int.tryParse(parts[1]) ?? 0;
  if (month < 1 || month > 12) return monthKey;
  return '${_monthNames[month - 1]} ${parts[0]}';
}

/// Groups talks by month preserving the incoming (newest-first) order.
List<TedMonthGroup> groupTedTalksByMonth(List<TedTalk> talks) {
  final groups = <String, List<TedTalk>>{};
  final order = <String>[];
  for (final talk in talks) {
    final key = talk.monthKey;
    if (!groups.containsKey(key)) {
      groups[key] = [];
      order.add(key);
    }
    groups[key]!.add(talk);
  }
  return [
    for (final key in order) TedMonthGroup(monthKey: key, talks: groups[key]!),
  ];
}

class TedTalksState {
  final List<TedTalk> talks;
  final DateTime? fetchedAt;
  final bool isOffline;
  final bool isRefreshing;
  final String? refreshError;

  const TedTalksState({
    required this.talks,
    this.fetchedAt,
    this.isOffline = false,
    this.isRefreshing = false,
    this.refreshError,
  });

  List<TedMonthGroup> get groups => groupTedTalksByMonth(talks);

  TedTalk? talkById(String id) {
    for (final talk in talks) {
      if (talk.id == id) return talk;
    }
    return null;
  }

  TedTalksState copyWith({
    List<TedTalk>? talks,
    DateTime? fetchedAt,
    bool? isOffline,
    bool? isRefreshing,
    String? refreshError,
    bool clearRefreshError = false,
  }) {
    return TedTalksState(
      talks: talks ?? this.talks,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      isOffline: isOffline ?? this.isOffline,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      refreshError: clearRefreshError
          ? null
          : (refreshError ?? this.refreshError),
    );
  }
}

/// Cache-first (24h TTL) with stale-while-revalidate: a stale cache is
/// shown immediately while a background refresh replaces it; manual
/// [refresh] forces the TED GraphQL endpoint.
class TedTalksController extends AsyncNotifier<TedTalksState> {
  TedTalksRepository get _repo => ref.read(tedTalksRepositoryProvider);

  @override
  Future<TedTalksState> build() async {
    final cached = await _repo.readCache();
    if (cached != null) {
      final stale = cached.isStaleAt(DateTime.now());
      if (stale) _refreshInBackground();
      return TedTalksState(
        talks: cached.talks,
        fetchedAt: cached.fetchedAt,
        isOffline: cached.source == TedTalksSource.seed,
        isRefreshing: stale,
      );
    }
    final result = await _repo.getTalks();
    return _stateFromResult(result);
  }

  TedTalksState _stateFromResult(TedTalksResult result) => TedTalksState(
    talks: result.talks,
    fetchedAt: result.fetchedAt,
    isOffline: result.source != TedTalksSource.network,
  );

  Future<void> _refreshInBackground() async {
    try {
      final result = await _repo.getTalks(forceRefresh: true);
      state = AsyncData(_stateFromResult(result));
    } catch (_) {
      final current = state.value;
      if (current != null) {
        state = AsyncData(
          current.copyWith(isRefreshing: false, isOffline: true),
        );
      }
    }
  }

  Future<void> refresh() async {
    final current = state.value;
    if (current != null) {
      state = AsyncData(
        current.copyWith(isRefreshing: true, clearRefreshError: true),
      );
    }
    try {
      final result = await _repo.getTalks(forceRefresh: true);
      state = AsyncData(_stateFromResult(result));
    } catch (e) {
      if (current != null) {
        // Keep showing cached/seed talks; surface the failure softly.
        state = AsyncData(
          current.copyWith(
            isRefreshing: false,
            isOffline: true,
            refreshError: e.toString(),
          ),
        );
      } else {
        state = AsyncError(e, StackTrace.current);
      }
    }
  }
}

final tedTalksProvider =
    AsyncNotifierProvider<TedTalksController, TedTalksState>(
      TedTalksController.new,
    );

/// Selected TED topic tag filter (null = all topics).
final tedTalkTagFilterProvider = StateProvider<String?>((ref) => null);

/// Single talk by slug, kept in sync with the [tedTalksProvider] list.
final tedTalkByIdProvider = Provider.autoDispose.family<TedTalk?, String>((
  ref,
  talkId,
) {
  final talks = ref.watch(tedTalksProvider).value?.talks;
  if (talks == null) return null;
  for (final talk in talks) {
    if (talk.id == talkId) return talk;
  }
  return null;
});
