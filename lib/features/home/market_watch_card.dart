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
/// Width a price needs at the reader's text scale. The bar labels use 16sp,
/// which is 21sp at 1.3x; a fixed card-width breakpoint misses that.
double _measurePrice(BuildContext context, String text) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: context.texts.labelSmall?.copyWith(fontWeight: FontWeight.w800),
    ),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
    textDirection: Directionality.of(context),
  )..layout();
  return painter.width;
}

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

              return LayoutBuilder(
                builder: (context, box) {
                  // Four price labels over four bars leave ~69dp each on a
                  // 320dp phone. Measure the widest scaled price against the
                  // width of one bar: at 1.3x, 12,000 taka needs ~108dp, so a
                  // fixed 360dp breakpoint would clip it. When it will not fit,
                  // the bars keep their captions and a full-width legend carries
                  // every exact price.
                  final f = AppFormat.of(context);
                  var widest = 0.0;
                  for (final product in rows) {
                    final width = _measurePrice(context, f.taka(product.price));
                    if (width > widest) widest = width;
                  }
                  final perBar = (box.maxWidth - 3 * Space.xs) / rows.length;
                  final narrow = perBar < widest + 4;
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
                        // The dearest listing is the one worth knowing, so it
                        // gets the filled bar and the others stay tinted.
                        selectedIndex: rows.length - 1,
                        accent: p.harvest,
                        height: 130,
                        labelMaxLines: 2,
                        showAllValues: !narrow,
                        valueLabel: narrow
                            ? null
                            : (point) => AppFormat.of(
                                context,
                              ).taka(point.value.round()),
                        emptyLabel: l.dashNoListings,
                      ),
                      if (narrow) ...[
                        const SizedBox(height: Space.xs),
                        for (final product in rows)
                          Padding(
                            padding: const EdgeInsets.only(bottom: Space.xxs),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    product.label(locale),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.texts.bodySmall,
                                  ),
                                ),
                                const SizedBox(width: Space.xs),
                                Text(
                                  AppFormat.of(context).taka(product.price),
                                  style: context.texts.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      const SizedBox(height: Space.xs),
                      Text(
                        l.dashMarketWatchHint,
                        style: context.texts.labelSmall?.copyWith(
                          color: p.onSurfaceMuted,
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}
