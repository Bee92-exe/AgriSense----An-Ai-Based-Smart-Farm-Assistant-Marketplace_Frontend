import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/badges.dart';
import '../../core/widgets/source_credit.dart';
import '../../data/models/news_item.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';

/// One Krishi Barta card.
///
/// Shared by the main list and the saved section so the two cannot drift into
/// looking like different kinds of content. Tapping records the read receipt
/// and then lets the caller refresh whatever list it is showing.
class NewsTile extends ConsumerWidget {
  const NewsTile({super.key, required this.item, this.onOpened});

  final NewsItem item;

  /// Called after the item was opened, so the owning screen can refresh its
  /// list (the unread dot and the saved flag both live in the server response).
  final VoidCallback? onOpened;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);
    final p = context.palette;
    final f = AppFormat.of(context);
    final locale = Localizations.localeOf(context).languageCode;

    return AppCard(
      padding: const EdgeInsets.all(Space.sm),
      onTap: () async {
        await ref.read(newsRepositoryProvider).markRead(item.id);
        // Tapping navigates; by the time the receipt lands this tile can be
        // gone, and the callback invalidates a provider through the caller's ref.
        if (!context.mounted) return;
        onOpened?.call();
        if (context.mounted) context.push('/news/${item.id}');
      },
      semanticLabel: item.title(locale),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Thumb(item: item),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        item.title(locale),
                        style: context.texts.titleSmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (!item.isRead) ...[
                      const SizedBox(width: Space.xs),
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(top: 6),
                        decoration: BoxDecoration(
                          color: p.primary,
                          shape: BoxShape.circle,
                        ),
                        // Read state is announced, not just coloured.
                        child: Semantics(label: l.actionSeeAll),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: Space.xxs),
                Text(
                  item.summary(locale),
                  style: context.texts.bodySmall
                      ?.copyWith(color: p.onSurfaceMuted),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: Space.xs),
                Wrap(
                  spacing: Space.xs,
                  runSpacing: Space.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SeverityChip(severity: item.severity, compact: true),
                    SourceCredit(
                      source: item.source,
                      style: context.texts.bodySmall
                          ?.copyWith(color: p.onSurfaceMuted),
                    ),
                    Text(
                      f.shortDate(item.publishedAt),
                      style: context.texts.bodySmall
                          ?.copyWith(color: p.onSurfaceMuted),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The story's picture, when it has one.
///
/// Loaded through our own API rather than the publisher's URL: a direct hotlink
/// is blocked by some sites and cannot be decoded on Flutter web without CORS
/// headers, which is why cards came out text-only. A story with no picture keeps
/// the category icon instead of reserving an empty frame.
class _Thumb extends ConsumerWidget {
  const _Thumb({required this.item});

  final NewsItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final fallback = Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: item.isUrgent ? p.errorContainer : p.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        item.category.icon,
        color: item.isUrgent ? p.error : p.onPrimaryContainer,
      ),
    );

    if (item.imageUrls.isEmpty) return fallback;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        '${ref.watch(apiClientProvider).baseUrl}/news/${item.id}/image/0',
        width: 84,
        height: 84,
        fit: BoxFit.cover,
        semanticLabel: item.title(Localizations.localeOf(context).languageCode),
        // A picture that fails to load is a missing picture, not a broken box
        // beside the headline.
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: p.surfaceSunken,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
      ),
    );
  }
}
