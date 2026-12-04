import 'package:flutter/material.dart';

import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/viz/donut_chart.dart';
import '../../core/viz/trend_chart.dart';
import '../../core/viz/viz_kit.dart';
import '../../core/widgets/app_card.dart';
import '../../data/models/growth.dart';
import '../../l10n/app_localizations.dart';

/// The admin dashboard's visual half: the platform's own trend, how much of
/// the vendor queue has been cleared, and where the money actually goes.
///
/// The trend is GMV per day rather than order count — an admin is watching the
/// marketplace's health, and a flat order count with rising value is a very
/// different week from the reverse.
class AdminSnapshot extends StatelessWidget {
  const AdminSnapshot({super.key, required this.overview});

  final AdminOverview overview;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;

    final pending = overview.pendingApprovals;
    final vendors = overview.vendors;
    final cleared = vendors <= 0 ? 1.0 : ((vendors - pending) / vendors);
    final health = cleared.clamp(0.0, 1.0);

    final vendorShare = overview.gmv30 - overview.commission30;
    final split = <VizPoint>[
      if (overview.commission30 > 0)
        VizPoint(l.dashCommission, overview.commission30.toDouble()),
      if (vendorShare > 0) VizPoint(l.dashVendorShare, vendorShare.toDouble()),
    ];

    final week = <VizPoint>[
      for (final point in overview.week)
        VizPoint(
          f.weekday(point.day),
          point.value,
          caption: f.taka(point.value.round()),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l.dashPlatformTitle,
          icon: Icons.monitor_heart_rounded,
        ),
        const SizedBox(height: Space.xs),
        AppCard(
          child: TrendChart(
            points: week,
            headline: l.adminGmv,
            trailing: Text(
              overview.week.isEmpty
                  ? '—'
                  : f.taka(overview.week.last.value.round()),
              style: context.texts.titleSmall,
            ),
            emptyLabel: l.dashNoRevenue,
          ),
        ),
        const SizedBox(height: Space.sm),
        AppCard(
          child: Row(
            children: [
              Gauge(
                value: health,
                label: l.dashApprovalClear,
                size: 124,
                accent: health >= 0.8 ? p.success : p.harvest,
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Fact(
                      icon: Icons.storefront_rounded,
                      colour: p.primary,
                      label: l.dashVendors,
                      value: f.number(vendors),
                    ),
                    _Fact(
                      icon: Icons.pending_actions_rounded,
                      colour: pending == 0 ? p.success : p.harvest,
                      label: l.dashPending,
                      value: f.number(pending),
                    ),
                    _Fact(
                      icon: Icons.error_outline_rounded,
                      colour: overview.openIssues == 0 ? p.success : p.error,
                      label: l.dashIssues,
                      value: f.number(overview.openIssues),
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
              Text(l.dashRevenueSplit, style: context.texts.titleSmall),
              const SizedBox(height: Space.sm),
              // The centre states the commission's share, not the taka total:
              // "৳১৮,৪২,৫০০" cannot fit a 120dp hole and the absolute figure
              // is already in the KPI row above.
              DonutChart(
                points: split,
                centreValue: overview.gmv30 <= 0
                    ? '—'
                    : f.percentFromFraction(
                        overview.commission30 / overview.gmv30,
                        decimals: 0,
                      ),
                centreLabel: l.dashCommission,
                size: 120,
                emptyLabel: l.dashNoRevenue,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({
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
