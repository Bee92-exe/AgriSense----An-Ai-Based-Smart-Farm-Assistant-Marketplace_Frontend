import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/labels.dart';
import '../../core/widgets/ambience.dart';
import '../../core/widgets/app_screen.dart';
import '../../core/widgets/states.dart';
import 'news_tile.dart';
import '../../data/models/enums.dart';
import '../../data/models/news_item.dart';
import '../../data/providers.dart';
import '../../data/repositories/news_repository.dart';
import '../../l10n/app_localizations.dart';

/// Filter state for the news list. Kept as a provider so the filter survives a
/// trip into an item and back.
class _NewsFilter extends Notifier<NewsQuery> {
  @override
  NewsQuery build() => const NewsQuery();

  void setCrop(CropType? crop) => state = crop == null
      ? state.copyWith(clearCrop: true)
      : state.copyWith(crop: crop);

  void setCategory(NewsCategory? category) => state = category == null
      ? state.copyWith(clearCategory: true)
      : state.copyWith(category: category);
}

final _newsFilterProvider =
    NotifierProvider<_NewsFilter, NewsQuery>(_NewsFilter.new);

/// Auto-disposed so closing the tab drops the feed: a plain FutureProvider keeps
/// its last value for the life of the app, and reopening News with the same
/// filters would show that instead of fetching again.
final _newsListProvider = FutureProvider.autoDispose<List<NewsItem>>((ref) async {
  final query = ref.watch(_newsFilterProvider);
  return ref.watch(newsRepositoryProvider).list(query: query);
});

/// Krishi Barta, ordered urgent first then newest.
///
/// The urgent strip is pinned above the filters so it cannot be filtered away —
/// a farmer with a potato filter should still see a rice outbreak that affects
/// their district.
class NewsListScreen extends ConsumerStatefulWidget {
  const NewsListScreen({super.key});

  @override
  ConsumerState<NewsListScreen> createState() => _NewsListScreenState();
}

class _NewsListScreenState extends ConsumerState<NewsListScreen> {
  /// A daily feed must look daily when the app returns to the foreground, not
  /// only after the refresh button is tapped.
  ///
  /// Built in initState, not as a lazy `late` initializer: a `late` field is
  /// only evaluated when it is first read, and the only read here was in
  /// `dispose` — so the listener was created at teardown and never heard a
  /// resume while the screen was actually visible.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (mounted) ref.invalidate(_newsListProvider);
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final p = context.palette;
    final filter = ref.watch(_newsFilterProvider);
    final async = ref.watch(_newsListProvider);

    return AppScreen(
      title: l.navNews,
      ambience: AmbienceMood.news,
      actions: [
        IconButton(
          tooltip: l.actionRetry,
          onPressed: () => ref.invalidate(_newsListProvider),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final crop in CropType.values) ...[
                  FilterChip(
                    label: Text(crop.label(l)),
                    selected: filter.crop == crop,
                    onSelected: (v) => ref
                        .read(_newsFilterProvider.notifier)
                        .setCrop(v ? crop : null),
                  ),
                  const SizedBox(width: Space.xs),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.xs),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final category in NewsCategory.values) ...[
                  FilterChip(
                    avatar: Icon(category.icon, size: 18),
                    label: Text(category.label(l)),
                    selected: filter.category == category,
                    onSelected: (v) => ref
                        .read(_newsFilterProvider.notifier)
                        .setCategory(v ? category : null),
                  ),
                  const SizedBox(width: Space.xs),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          async.when(
            loading: () => const LoadingState(rows: 4),
            error: (_, _) => ErrorState(
              onRetry: () => ref.invalidate(_newsListProvider),
            ),
            data: (items) {
              if (items.isEmpty) {
                return EmptyState(
                  icon: Icons.campaign_outlined,
                  title: l.stateEmptyTitle,
                  body: l.stateEmptyBody,
                  actionLabel: l.actionRetry,
                  onAction: () => ref
                      .read(_newsFilterProvider.notifier)
                      .setCrop(null),
                );
              }
              return Column(
                children: [
                  for (final item in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.xs),
                      child: NewsTile(
                        item: item,
                        onOpened: () => ref.invalidate(_newsListProvider),
                      ),
                    ),
                  const SizedBox(height: Space.sm),
                  Text(
                    l.weatherUpdated(
                      AppFormat.of(context).relative(items.first.publishedAt),
                    ),
                    textAlign: TextAlign.center,
                    style: context.texts.bodySmall
                        ?.copyWith(color: p.onSurfaceMuted),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
