import 'package:flutter/material.dart';

import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/viz/donut_chart.dart';
import '../../core/viz/trend_chart.dart';
import '../../core/viz/viz_kit.dart';
import '../../core/widgets/app_card.dart';
import '../../data/models/enums.dart';
import '../../data/models/growth.dart';
import '../../data/models/ops.dart';
import '../../l10n/app_localizations.dart';

/// The vendor dashboard's visual half: how the week is going, whether the
/// shelves are full, and where the orders are sitting.
///
/// Follows DESIGN.md: the trend carries the shape, the gauge answers a
/// yes/no about stock, and the donut splits the order pipeline into parts a
/// shopkeeper actually names out loud.
class VendorSnapshot extends StatelessWidget {
  const VendorSnapshot({super.key, required this.desk, required this.week});

  final VendorDesk desk;
  final List<TrendPoint> week;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;

    final products = desk.products;
    final inStock = products.where((product) => product.stock > 0).length;
    final low = desk.lowStock.length;
    final out = products.length - inStock;
    final health = products.isEmpty ? 0.0 : inStock / products.length;

    var waiting = 0;
    var moving = 0;
    var done = 0;
    var lost = 0;
    for (final entry in desk.orders) {
      switch (entry.order.status) {
        case OrderStatus.pending:
          waiting++;
        case OrderStatus.confirmed:
        case OrderStatus.shipped:
          moving++;
        case OrderStatus.delivered:
          done++;
        case OrderStatus.rejected:
        case OrderStatus.cancelled:
          lost++;
      }
    }

    final pipeline = <VizPoint>[
      if (waiting > 0) VizPoint(l.dashOrdersWaiting, waiting.toDouble()),
      if (moving > 0) VizPoint(l.dashOrdersMoving, moving.toDouble()),
      if (done > 0) VizPoint(l.dashOrdersDone, done.toDouble()),
      if (lost > 0) VizPoint(l.dashOrdersLost, lost.toDouble()),
    ];

    final weekPoints = <VizPoint>[
      for (final point in week)
        VizPoint(
          f.weekday(point.day),
          point.value,
          caption: f.taka(point.value.round()),
        ),
    ];

    final change = week.length < 2 || week.first.value == 0
        ? null
        : (week.last.value - week.first.value) / week.first.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: TrendChart(
            points: weekPoints,
            headline: l.vendorWeekSales,
            // The amount and the change get their own column: "৬,৬০০ ৳" broke
            // across lines when it shared the headline at 390dp.
            trailing: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (week.isNotEmpty)
                  Text(
                    f.taka(week.last.value.round()),
                    style: context.texts.titleSmall,
                  ),
                if (change != null) _ChangePill(change: change),
              ],
            ),
            emptyLabel: l.dashNoOrders,
          ),
        ),
        const SizedBox(height: Space.sm),
        AppCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Gauge(
                value: health,
                label: l.dashStockHealth,
                size: 124,
                accent: health >= 0.7 ? p.success : p.harvest,
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _StockFact(
                      icon: Icons.inventory_2_rounded,
                      colour: p.success,
                      label: l.dashStockOk,
                      value: f.number(inStock),
                    ),
                    _StockFact(
                      icon: Icons.warning_amber_rounded,
                      colour: p.harvest,
                      label: l.dashStockLow,
                      value: f.number(low),
                    ),
                    _StockFact(
                      icon: Icons.remove_shopping_cart_rounded,
                      colour: p.error,
                      label: l.dashStockOut,
                      value: f.number(out),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.dashOrderStages, style: context.texts.titleSmall),
              const SizedBox(height: Space.sm),
              DonutChart(
                points: pipeline,
                centreValue: f.number(desk.orders.length),
                centreLabel: l.navOrders,
                size: 120,
                emptyLabel: l.dashNoOrders,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StockFact extends StatelessWidget {
  const _StockFact({
    required this.icon,
    required this.colour,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color colour;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        children: [
          Icon(icon, size: 16, color: colour),
          const SizedBox(width: Space.xs),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.texts.bodySmall?.copyWith(color: p.onSurfaceMuted),
            ),
          ),
          Text(
            value,
            style: context.texts.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChangePill extends StatelessWidget {
  const _ChangePill({required this.change});

  final double change;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final up = change >= 0;
    final colour = up ? p.success : p.error;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.xs, vertical: 2),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.14),
        borderRadius: Radii.chipAll,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            up ? Icons.trending_up_rounded : Icons.trending_down_rounded,
            size: 14,
            color: colour,
          ),
          const SizedBox(width: 2),
          Text(
            AppFormat.of(context).percentFromFraction(change.abs()),
            style: context.texts.labelSmall?.copyWith(
              color: colour,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
