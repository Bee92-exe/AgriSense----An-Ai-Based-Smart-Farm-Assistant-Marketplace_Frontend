import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/viz/trend_chart.dart';
import '../../core/viz/viz_kit.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/states.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';

/// What the haat is charging right now.
///
/// This card used to plot a seven-day paddy price series typed into the source:
/// the market API has no price-range query, so those numbers were a placeholder
/// wearing a "sample data" label. A dashboard should not carry a chart nobody
/// can trust, so it reads the live listing feed instead — every bar is a real
/// price from a real shop, and the line underneath says which feed it is.
class MarketWatchCard extends ConsumerWidget {
  const MarketWatchCard({super.key});

  /// More than four bars is a list, not a glance.
  static const _maxRows = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);
    final p = context.palette;
    final feed = ref.watch(marketFeedProvider);
    final locale = Localizations.localeOf(context).languageCode;

    final muted = context.texts.bodySmall?.copyWith(color: p.onSurfaceMuted);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: l.dashMarketWatch,
            icon: Icons.storefront_rounded,
          ),
          const SizedBox(height: Space.xs),
          feed.when(
            loading: () => const LoadingState(rows: 2, showHeader: false),
            error: (_, _) => Text(l.dashNoListings, style: muted),
            data: (products) {
              final listed = products.where((item) => item.inStock).toList()
                ..sort((a, b) => a.price.compareTo(b.price));
              if (listed.isEmpty) {
                return Text(l.dashNoListings, style: muted);
              }

              final rows = listed.take(_maxRows).toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  VizBarChart(
                    points: [
                      for (final product in rows)
                        VizPoint(
                          product.label(locale),
                          product.price.toDouble(),
                          caption: product.vendor.shopName,
                        ),
                    ],
                    // The dearest listing is the one worth knowing, so it gets
                    // the filled bar and the others stay tinted behind it.
                    selectedIndex: rows.length - 1,
                    accent: p.harvest,
                    height: 130,
                    labelMaxLines: 2,
                    showAllValues: true,
                    valueLabel: (point) =>
                        AppFormat.of(context).taka(point.value.round()),
                    emptyLabel: l.dashNoListings,
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    l.dashMarketWatchHint,
                    style: context.texts.labelSmall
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
