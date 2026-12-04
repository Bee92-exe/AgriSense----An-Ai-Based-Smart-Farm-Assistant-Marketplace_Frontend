import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/viz/donut_chart.dart';
import '../../core/viz/trend_chart.dart';
import '../../core/viz/viz_kit.dart';
import '../../core/widgets/app_card.dart';
import '../../data/models/diagnosis.dart';
import '../../data/models/enums.dart';
import '../../data/models/weather.dart';
import '../../l10n/app_localizations.dart';
import 'home_providers.dart';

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
        _CropHealthCard(diagnoses: diagnoses.value),
        const SizedBox(height: Space.sm),
        const _PriceCard(),
      ],
    );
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
                  value: f.number(alerts),
                  label: l.dashAlerts,
                  accent: alerts > 0 ? p.error : p.success,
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
              style:
                  context.texts.labelSmall?.copyWith(color: p.onSurfaceMuted),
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
                      value: f.number(
                        items.where((d) => d.disease != null).length,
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
    return Row(
      children: [
        Icon(icon, size: 16, color: p.onSurfaceMuted),
        const SizedBox(width: 6),
        Text(value, style: context.texts.titleSmall),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.texts.labelSmall?.copyWith(color: p.onSurfaceMuted),
          ),
        ),
      ],
    );
  }
}

/// What the farmer's main crop is fetching this week.
///
/// The numbers are a seeded series: the market API exposes today's price only,
/// so a seven-day history is a UI placeholder until the price endpoint grows a
/// range query. Labelled as a sample on screen so it is never mistaken for live.
/// shortcut: seeded price series, upgrade when /market/prices accepts `from`/`to`.
class _PriceCard extends StatelessWidget {
  const _PriceCard();

  static const _paddyPrice = <double>[27.4, 27.9, 28.3, 27.8, 28.9, 29.2, 29.6];

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;

    final points = [
      for (var i = 0; i < _paddyPrice.length; i++)
        VizPoint(
          ['শনি', 'রবি', 'সোম', 'মঙ্গল', 'বুধ', 'বৃহঃ', 'শুক্র'][i],
          _paddyPrice[i],
        ),
    ];
    final latest = _paddyPrice.last;
    final change = (_paddyPrice.last - _paddyPrice.first) / _paddyPrice.first;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: l.dashPaddyPrice,
            icon: Icons.trending_up_rounded,
          ),
          const SizedBox(height: Space.xs),
                    // A price is a trend, not a set of comparable bars: bars scaled to a
          // 27–30৳ range all look identical, which reads as "nothing changed".
          TrendChart(
            points: points,
            accent: p.harvest,
            height: 108,
          ),
          const SizedBox(height: Space.xs),
          // Wrap, not Row: at 320dp with Bangla at 1.3x the price and the change
          // cannot share a line, and a Row would clip the value.
          Wrap(
            spacing: Space.xs,
            runSpacing: Space.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '৳${f.number(latest, decimals: 0)} / মন',
                style: context.texts.titleSmall,
              ),
              Icon(
                change >= 0
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
                size: 16,
                color: change >= 0 ? p.success : p.error,
              ),
              Text(
                f.percentFromFraction(change.abs(), decimals: 1),
                style: context.texts.labelSmall?.copyWith(
                  color: change >= 0 ? p.success : p.error,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.xxs),
          Text(
            l.dashSamplePrices,
            style: context.texts.labelSmall?.copyWith(color: p.onSurfaceMuted),
          ),
        ],
      ),
    );
  }
}
