import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/session_provider.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/widgets/app_screen.dart';
import '../../core/widgets/states.dart';
import '../../data/models/news_item.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';
import 'news_tile.dart';

/// The farmer's bookmarks.
///
/// Deliberately its own provider rather than a filter on the news list: the
/// order is when it was saved, not when it was published, and the list's crop
/// and category filters must not narrow what someone chose to keep.
final savedNewsProvider = FutureProvider.autoDispose<List<NewsItem>>((ref) async {
  // Bookmarks belong to one account. Keying the provider on the signed-in user
  // makes a new sign-in refetch; without it the previous farmer's list stayed
  // cached and the next person on a shared phone saw it without a request.
  final userId = ref.watch(currentUserProvider.select((user) => user?.id));
  if (userId == null) return const [];
  return ref.watch(newsRepositoryProvider).saved();
});

class SavedNewsScreen extends ConsumerWidget {
  const SavedNewsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);
    final async = ref.watch(savedNewsProvider);

    return AppScreen(
      title: l.navSavedNews,
      child: async.when(
        loading: () => const LoadingState(rows: 3),
        error: (_, _) => ErrorState(
          onRetry: () => ref.invalidate(savedNewsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyState(
              icon: Icons.bookmark_border_rounded,
              title: l.savedNewsEmptyTitle,
              body: l.savedNewsEmptyBody,
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final item in items) ...[
                NewsTile(
                  item: item,
                  onOpened: () => ref.invalidate(savedNewsProvider),
                ),
                const SizedBox(height: Space.sm),
              ],
            ],
          );
        },
      ),
    );
  }
}
