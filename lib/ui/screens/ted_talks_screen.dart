import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/ted_talk.dart';
import '../../state/ted_talks/ted_talks_controller.dart';

/// Latest TED Talks (last 6 months, filled to 60) grouped by month.
///
/// Data is cache-first (24h TTL, stale-while-revalidate) — see
/// `TedTalksController`. Pull-to-refresh or the AppBar button forces a
/// fresh fetch from ted.com.
class TedTalksScreen extends ConsumerWidget {
  const TedTalksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tedAsync = ref.watch(tedTalksProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('TED Talks Practice'),
        actions: const [_RefreshButton()],
      ),
      body: tedAsync.when(
        data: (state) => _TedTalksList(state: state),
        loading: () => const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Loading latest TED Talks…'),
            ],
          ),
        ),
        error: (e, _) => _ErrorView(
          message: e.toString(),
          onRetry: () => ref.read(tedTalksProvider.notifier).refresh(),
        ),
      ),
    );
  }
}

class _RefreshButton extends ConsumerWidget {
  const _RefreshButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isRefreshing = ref.watch(
      tedTalksProvider.select((s) => s.value?.isRefreshing ?? false),
    );
    return IconButton(
      tooltip: 'Refresh talks',
      onPressed: isRefreshing
          ? null
          : () => ref.read(tedTalksProvider.notifier).refresh(),
      icon: isRefreshing
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.refresh),
    );
  }
}

class _TedTalksList extends ConsumerWidget {
  final TedTalksState state;
  const _TedTalksList({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tagFilter = ref.watch(tedTalkTagFilterProvider);
    final visibleTalks = tagFilter == null
        ? state.talks
        : state.talks.where((t) => t.topics.contains(tagFilter)).toList();
    final groups = groupTedTalksByMonth(visibleTalks);
    return RefreshIndicator(
      onRefresh: () => ref.read(tedTalksProvider.notifier).refresh(),
      child: CustomScrollView(
        slivers: [
          if (state.isOffline)
            const SliverToBoxAdapter(child: _OfflineBanner()),
          if (state.refreshError != null)
            SliverToBoxAdapter(
              child: _OfflineBanner(message: state.refreshError!),
            ),
          SliverToBoxAdapter(child: _TagFilterBar(talks: state.talks)),
          for (final group in groups) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tedMonthLabel(group.monthKey),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      '${group.talks.length} talks',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            SliverList.builder(
              itemCount: group.talks.length,
              itemBuilder: (context, index) =>
                  _TalkTile(talk: group.talks[index]),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _TagFilterBar extends ConsumerWidget {
  final List<TedTalk> talks;
  const _TagFilterBar({required this.talks});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(tedTalkTagFilterProvider);
    final counts = <String, int>{};
    for (final talk in talks) {
      for (final tag in talk.topics) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final tags = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (tags.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        children: [
          ChoiceChip(
            label: const Text('All topics'),
            selected: selected == null,
            onSelected: (_) =>
                ref.read(tedTalkTagFilterProvider.notifier).state = null,
          ),
          const SizedBox(width: 8),
          for (final entry in tags.take(20)) ...[
            ChoiceChip(
              label: Text('${entry.key} (${entry.value})'),
              selected: selected == entry.key,
              onSelected: (_) =>
                  ref.read(tedTalkTagFilterProvider.notifier).state = entry.key,
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  final String? message;
  const _OfflineBanner({this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off, size: 18, color: Colors.amber.shade900),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message ?? 'You are offline — showing saved talks.',
              style: TextStyle(color: Colors.amber.shade900),
            ),
          ),
        ],
      ),
    );
  }
}

class _TalkTile extends StatelessWidget {
  final TedTalk talk;
  const _TalkTile({required this.talk});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: ListTile(
        contentPadding: const EdgeInsets.all(10),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            width: 72,
            height: 44,
            child: talk.thumbnailUrl != null
                ? Image.network(
                    talk.thumbnailUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const _ThumbPlaceholder(),
                  )
                : const _ThumbPlaceholder(),
          ),
        ),
        title: Text(talk.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '${talk.speaker} • ${_formatDate(talk.publishedAt)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.mic, size: 20),
        onTap: () => context.push('/practice/${talk.id}'),
      ),
    );
  }
}

class _ThumbPlaceholder extends StatelessWidget {
  const _ThumbPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: const Icon(Icons.play_circle_outline),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48),
            const SizedBox(height: 16),
            Text(
              'Could not load TED Talks.\n$message',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatDate(DateTime date) {
  final local = date.toLocal();
  final mm = local.month.toString().padLeft(2, '0');
  final dd = local.day.toString().padLeft(2, '0');
  return '$dd/$mm/${local.year}';
}
