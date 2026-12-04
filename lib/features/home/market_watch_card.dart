import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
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
              // Scaled to the most expensive of the shown rows, not to the whole
              // catalogue: one outlier would flatten every other bar into a stub.
              final ceiling = rows.fold<int>(
                0,
                (top, item) => item.price > top ? item.price : top,
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final product in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.xs),
                      child: _PriceBar(
                        name: product.label(locale),
                        shop: product.vendor.shopName,
                        price: product.price,
                        fraction: ceiling == 0 ? 0 : product.price / ceiling,
                      ),
                    ),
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

/// One listing: what it is, who sells it, and how it compares on price.
class _PriceBar extends StatelessWidget {
  const _PriceBar({
    required this.name,
    required this.shop,
    required this.price,
    required this.fraction,
  });

  final String name;
  final String shop;
  final int price;

  /// This listing's price against the dearest of the rows shown, 0–1.
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Row(
      children: [
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.bodySmall,
              ),
              Text(
                shop,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.labelSmall
                    ?.copyWith(color: p.onSurfaceMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: Space.xs),
        Expanded(
          flex: 3,
          child: Container(
            height: 10,
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: p.surfaceSunken,
              borderRadius: Radii.chipAll,
              border: Border.all(color: p.outline, width: p.borderWidth),
            ),
            child: FractionallySizedBox(
              widthFactor: fraction.clamp(0.02, 1.0),
              child: Container(
                height: 10,
                decoration: BoxDecoration(
                  color: p.harvest,
                  borderRadius: Radii.chipAll,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Space.xs),
        Text(
          AppFormat.of(context).taka(price),
          style: context.texts.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
