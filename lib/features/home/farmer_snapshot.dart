import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/viz/donut_chart.dart';
import '../../core/viz/trend_chart.dart';
import '../../core/viz/viz_kit.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/states.dart';
import '../../data/models/diagnosis.dart';
import '../../data/models/enums.dart';
import '../../data/models/produce.dart';
import '../../data/models/weather.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';
import 'home_providers.dart';
import 'market_watch_card.dart';

/// The farmer's at-a-glance health strip.
///
/// Home used to answer "what can I do" with a grid of six tiles and nothing
/// else, so the screen was all verbs and no facts: a farmer could not see how
/// the week is going without opening another screen. This section answers the
/// factual half — weather, alerts, crop checks, and what the crop is worth —
/// with numbers and charts rather than sentences.
class FarmerSnapshot extends ConsumerWidget {
  const FarmerSnapshot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weather = ref.watch(homeWeatherProvider);
    final diagnoses = ref.watch(diagnosisHistoryProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _KpiGrid(weather: weather.value, diagnoses: diagnoses.value),
        const SizedBox(height: Space.sm),
        _WeatherWeekCard(weather: weather.value),
        const SizedBox(height: Space.sm),
        const AuctionSalesCard(),
        const SizedBox(height: Space.sm),
        _CropHealthCard(diagnoses: diagnoses.value),
        const SizedBox(height: Space.sm),
        const MarketWatchCard(),
      ],
    );
  }
}

/// What the auction has actually paid this farmer.
///
/// The strip above counts weather and leaf checks; none of it answers the
/// question a farmer asks after harvest — "what did I sell, and what did it
/// bring". This card answers it from the server's totals rather than from the
/// page of sales the list screen holds, so the number does not quietly stop
/// growing after the hundredth sale.
/// Width the amount needs at the reader's text scale. A fixed dp threshold
/// cannot know that a 16sp Bangla total becomes 21sp at 1.3x.
double _measureAmount(BuildContext context, String text) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: context.texts.titleSmall),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
    textDirection: Directionality.of(context),
  )..layout();
  return painter.width;
}

class AuctionSalesCard extends ConsumerWidget {
  const AuctionSalesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;
    final summary = ref.watch(produceSummaryProvider);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: l.dashSalesTitle, icon: Icons.gavel_rounded),
          const SizedBox(height: Space.xs),
          summary.when(
            loading: () => const LoadingState(rows: 1, showHeader: false),
            // A failed summary request says nothing about whether the farmer
            // has listings. Only a successful empty response may say that.
            error: (_, _) => ErrorState(
              body: l.stateErrorBody,
              onRetry: () => ref.invalidate(produceSummaryProvider),
            ),
            data: (data) {
              // No sales is not the same as an empty block. The farmer with two
              // live lots and no settlement still needs the "on the block"
              // number, so the message is tied to salesCount alone.
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data.salesCount == 0) ...[
                    Text(l.dashSalesEmpty, style: context.texts.bodyMedium),
                    const SizedBox(height: Space.xxs),
                    Text(
                      l.dashSalesEmptyBody,
                      style: context.texts.bodySmall?.copyWith(
                        color: p.onSurfaceMuted,
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                  LayoutBuilder(
                    builder: (context, box) {
                      // Two columns leave ~58dp per amount on a 320dp phone.
                      // Decide from the measured, text-scaled width instead of
                      // a fixed dp breakpoint: 13,800 taka needs 129dp at 16sp
                      // and 167dp at 1.3x.
                      final amounts = <String>[
                        f.taka(data.total),
                        '${f.number(data.quantityMaund, decimals: data.quantityMaund % 1 == 0 ? 0 : 1)} ${l.produceMaundUnit}',
                        f.number(data.salesCount),
                        f.number(data.liveLots),
                      ];
                      var widest = 0.0;
                      for (final amount in amounts) {
                        final width = _measureAmount(context, amount);
                        if (width > widest) widest = width;
                      }
                      final half = (box.maxWidth - Space.xs) / 2;
                      final narrow = half < widest + 4;
                      final facts = <Widget>[
                        _MiniFact(
                          value: f.taka(data.total),
                          label: l.dashSalesEarned,
                          icon: Icons.payments_rounded,
                        ),
                        _MiniFact(
                          value:
                              '${f.number(data.quantityMaund, decimals: data.quantityMaund % 1 == 0 ? 0 : 1)} ${l.produceMaundUnit}',
                          label: l.dashSalesMaund,
                          icon: Icons.scale_rounded,
                        ),
                        _MiniFact(
                          value: f.number(data.salesCount),
                          label: l.dashSalesCount,
                          icon: Icons.receipt_long_rounded,
                        ),
                        _MiniFact(
                          value: f.number(data.liveLots),
                          label: l.dashSalesLive,
                          icon: Icons.hourglass_bottom_rounded,
                        ),
                      ];
                      if (narrow) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final fact in facts) ...[
                              fact,
                              const SizedBox(height: Space.xs),
                            ],
                          ],
                        );
                      }
                      return Column(
                        children: [
                          Row(
                            children: [
                              SizedBox(width: half, child: facts[0]),
                              const SizedBox(width: Space.xs),
                              SizedBox(width: half, child: facts[1]),
                            ],
                          ),
                          const SizedBox(height: Space.xs),
                          Row(
                            children: [
                              SizedBox(width: half, child: facts[2]),
                              const SizedBox(width: Space.xs),
                              SizedBox(width: half, child: facts[3]),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: Space.sm),
                  Text(
                    l.dashSalesByDay,
                    style: context.texts.labelSmall?.copyWith(
                      color: p.onSurfaceMuted,
                    ),
                  ),
                  const SizedBox(height: Space.xxs),
                  VizBarChart(
                    points: [
                      for (final day in _lastDays(data.byDay))
                        VizPoint(_dayLabel(day.day, f), day.total.toDouble()),
                    ],
                    accent: p.harvest,
                    height: 110,
                    emptyLabel: l.dashSalesEmpty,
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// The last seven days of trade, oldest first, so the newest bar is the one
  /// the chart highlights and the axis reads left to right.
  static List<ProduceDayTotal> _lastDays(List<ProduceDayTotal> days) {
    final sorted = [...days]..sort((a, b) => a.day.compareTo(b.day));
    return sorted.length <= 7 ? sorted : sorted.sublist(sorted.length - 7);
  }

  /// `১২/০৬` — the day without the year, in the reader's own digits.
  String _dayLabel(String isoDay, AppFormat f) {
    final parts = isoDay.split('-');
    if (parts.length != 3) return isoDay;
    final day = int.tryParse(parts[2]);
    final month = int.tryParse(parts[1]);
    if (day == null || month == null) return isoDay;
    return '${f.number(day)}/${f.number(month)}';
  }
}

/// Four tiles: today's heat, the week's rain, the alerts that need a look, and
/// how many checks were run. Each carries a sparkline or a count, never just a
/// label, because a tile without a number is a menu item.
class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.weather, required this.diagnoses});

  final WeatherReport? weather;
  final List<Diagnosis>? diagnoses;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;

    final forecast = weather?.forecast ?? const <WeatherDay>[];
    final maxTemps = [for (final day in forecast) day.maxC];
    final rain = forecast.fold<double>(0, (sum, day) => sum + day.rainMm);
    final alerts = weather?.alerts.length ?? 0;
    final checks = diagnoses?.length ?? 0;

    // Intrinsic height so the two tiles in a row end at the same edge even when
    // only one of them carries a sparkline.
    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _SnapshotTile(
                  icon: Icons.thermostat_rounded,
                  value: weather == null
                      ? '—'
                      : '${f.number(weather!.current.tempC, decimals: 0)}°',
                  label: l.dashTodayTemp,
                  accent: p.primary,
                  spark: maxTemps,
                ),
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: _SnapshotTile(
                  icon: Icons.water_drop_rounded,
                  value: forecast.isEmpty
                      ? '—'
                      : '${f.number(rain, decimals: 0)} ${l.unitMm}',
                  label: l.dashRainWeek,
                  accent: p.info,
                  spark: [for (final day in forecast) day.rainMm],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.xs),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _SnapshotTile(
                  icon: Icons.notifications_active_rounded,
                  // A failed weather request is not a quiet day: the other two
                  // tiles already show a dash when the report is missing, and a
                  // green zero here read as "no warnings" instead.
                  value: weather == null ? '—' : f.number(alerts),
                  label: l.dashAlerts,
                  accent: weather == null
                      ? p.onSurfaceMuted
                      : (alerts > 0 ? p.error : p.success),
                ),
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: _SnapshotTile(
                  icon: Icons.center_focus_strong_rounded,
                  value: f.number(checks),
                  label: l.dashChecks,
                  accent: p.harvest,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SnapshotTile extends StatelessWidget {
  const _SnapshotTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.accent,
    this.spark,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color accent;
  final List<double>? spark;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return AppCard(
      padding: const EdgeInsets.all(Space.sm),
      // stretch, not start: a CustomPaint in a start-aligned column is handed
      // loose width and collapses the sparkline to a stub.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: p.outline, width: p.borderWidth),
                ),
                child: Icon(icon, size: 17, color: accent),
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.labelSmall?.copyWith(
                    color: p.onSurfaceMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.xs),
          Text(value, maxLines: 1, style: context.texts.headlineMedium),
          if (spark != null && spark!.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: Space.xxs),
              child: Sparkline(values: spark!, accent: accent),
            ),
        ],
      ),
    );
  }
}

/// The week's weather as a shape, not a sentence: the daily maximum against a
/// three-rule horizon, so "is it getting hotter" is answered before reading
/// anything.
class _WeatherWeekCard extends StatelessWidget {
  const _WeatherWeekCard({required this.weather});

  final WeatherReport? weather;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;

    final forecast = weather?.forecast ?? const <WeatherDay>[];
    final points = [
      for (final day in forecast) VizPoint(f.weekday(day.date), day.maxC),
    ];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: l.dashWeatherWeek,
            icon: Icons.show_chart_rounded,
          ),
          const SizedBox(height: Space.xs),
          TrendChart(
            points: points,
            accent: p.primary,
            height: 120,
            headline: points.isEmpty
                ? null
                : '${l.dashMaxTempLabel} '
                      '${f.number(points.last.value, decimals: 0)}°',
            emptyLabel: l.dashNoForecast,
          ),
          if (weather != null) ...[
            const SizedBox(height: Space.xxs),
            Text(
              '${l.dashUpdated} ${f.relative(weather!.updatedAt)}',
              style: context.texts.labelSmall?.copyWith(
                color: p.onSurfaceMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One gauge for the only rate a farmer can act on: how reliable this week's
/// checks were, with the two counts underneath.
class _CropHealthCard extends StatelessWidget {
  const _CropHealthCard({required this.diagnoses});

  final List<Diagnosis>? diagnoses;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;

    final items = diagnoses ?? const <Diagnosis>[];
    double average = 0;
    if (items.isNotEmpty) {
      var total = 0.0;
      for (final item in items) {
        total += item.confidence;
      }
      average = total / items.length;
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: l.dashFarmHealth, icon: Icons.eco_rounded),
          const SizedBox(height: Space.xs),
          Row(
            children: [
              Gauge(
                value: average,
                label: l.dashAvgConfidence,
                accent: average >= 0.75
                    ? p.success
                    : (average >= 0.5 ? p.warning : p.error),
                size: 140,
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _MiniFact(
                      value: f.number(items.length),
                      label: l.dashChecks,
                      icon: Icons.fact_check_rounded,
                    ),
                    const SizedBox(height: Space.xs),
                    _MiniFact(
                      // A healthy leaf carries a disease object with
                      // `isHealthy`, so counting on `disease != null` reported
                      // healthy checks as detections.
                      value: f.number(
                        items
                            .where((d) => d.canShowDisease && !d.isHealthy)
                            .length,
                      ),
                      label: l.dashDetected,
                      icon: Icons.coronavirus_rounded,
                    ),
                    const SizedBox(height: Space.xs),
                    _MiniFact(
                      value: f.number(
                        items
                            .where((d) => d.syncStatus != SyncStatus.synced)
                            .length,
                      ),
                      label: l.dashPendingSync,
                      icon: Icons.cloud_off_rounded,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniFact extends StatelessWidget {
  const _MiniFact({
    required this.value,
    required this.label,
    required this.icon,
  });

  final String value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // The amount gets the whole width and the icon sits with the caption. A
    // half-width value in a Row clipped ordinary taka amounts on small phones.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.texts.titleSmall,
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Icon(icon, size: 16, color: p.onSurfaceMuted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.labelSmall?.copyWith(
                  color: p.onSurfaceMuted,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
