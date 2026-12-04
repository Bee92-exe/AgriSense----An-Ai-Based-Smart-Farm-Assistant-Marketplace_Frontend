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

/// The expert dashboard's visual half.
///
/// An expert is judged on two things — does the queue stay answered, and do
/// the consultations happen — so the gauge is the answer rate and the donut is
/// the booking book. The trend shows whether this week was busier than the
/// last one, which is the number that decides whether to open more slots.
class ExpertSnapshot extends StatelessWidget {
  const ExpertSnapshot({super.key, required this.desk});

  final ExpertDesk desk;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;

    // Every number on this card is derived from the two counts printed beside
    // the gauge. Deriving the rate from `questions.length` instead made it
    // disagree with them, because that list also holds answered history.
    final answered = desk.questions.where((q) => q.answered).length;
    final open = desk.openQuestions.length;
    final total = answered + open;
    final rate = total == 0 ? 0.0 : answered / total;

    // Seven days ending today, so an empty day still holds its column.
    final today = DateTime.now();
    final days = <DateTime>[
      for (var back = 6; back >= 0; back--)
        DateTime(today.year, today.month, today.day - back),
    ];
    final perDay = <VizPoint>[
      for (final day in days)
        VizPoint(
          f.weekday(day),
          desk.questions
              .where(
                (q) =>
                    q.createdAt.year == day.year &&
                    q.createdAt.month == day.month &&
                    q.createdAt.day == day.day,
              )
              .length
              .toDouble(),
          caption: f.shortDate(day),
        ),
    ];
    final weekTotal = perDay.fold<double>(0, (sum, point) => sum + point.value);

    var upcoming = 0;
    var finished = 0;
    var dropped = 0;
    for (final booking in desk.bookings) {
      switch (booking.status) {
        case 'done':
          finished++;
        case 'cancelled':
          dropped++;
        default:
          upcoming++;
      }
    }
    final pipeline = <VizPoint>[
      if (upcoming > 0) VizPoint(l.dashBooked, upcoming.toDouble()),
      if (finished > 0) VizPoint(l.dashFinished, finished.toDouble()),
      if (dropped > 0) VizPoint(l.dashCancelled, dropped.toDouble()),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l.dashExpertTitle, icon: Icons.insights_rounded),
        const SizedBox(height: Space.xs),
        AppCard(
          child: TrendChart(
            points: perDay,
            headline: l.dashQuestions,
            trailing: Text(
              f.number(weekTotal),
              style: context.texts.titleSmall,
            ),
            accent: p.aiAccent,
            emptyLabel: l.dashNoQuestions,
          ),
        ),
        const SizedBox(height: Space.sm),
        AppCard(
          child: Row(
            children: [
              Gauge(
                value: rate,
                label: l.dashAnswerRate,
                size: 124,
                accent: rate >= 0.8 ? p.success : p.harvest,
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Fact(
                      icon: Icons.check_circle_rounded,
                      colour: p.success,
                      label: l.dashAnswered,
                      value: f.number(answered),
                    ),
                    _Fact(
                      icon: Icons.hourglass_top_rounded,
                      colour: open == 0 ? p.success : p.error,
                      label: l.dashUnanswered,
                      value: f.number(open),
                    ),
                    _Fact(
                      icon: Icons.star_rounded,
                      colour: p.harvest,
                      label: l.expertRating,
                      value: desk.rating.toStringAsFixed(1),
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
              Text(l.dashBookings, style: context.texts.titleSmall),
              const SizedBox(height: Space.sm),
              DonutChart(
                points: pipeline,
                centreValue: f.number(desk.bookings.length),
                centreLabel: l.dashBookings,
                size: 120,
                emptyLabel: l.dashNoQuestions,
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
