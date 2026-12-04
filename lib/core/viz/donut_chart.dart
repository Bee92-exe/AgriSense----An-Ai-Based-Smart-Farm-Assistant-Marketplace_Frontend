import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_metrics.dart';
import '../theme/app_theme.dart';
import 'viz_kit.dart';

/// A donut with a total in the middle and a legend beside it.
///
/// Used when the question is "what is this made of" — three to five parts at
/// most. More than five segments stops being readable at 390dp; use a bar chart
/// instead.
class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.points,
    required this.centreValue,
    required this.centreLabel,
    this.size = 132,
    this.emptyLabel = '—',
  });

  final List<VizPoint> points;
  final String centreValue;
  final String centreLabel;
  final double size;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (points.isEmpty) return VizEmpty(label: emptyLabel, height: size);

    final colours = chartSeries(p);
    final total = points.fold<double>(0, (sum, point) => sum + point.value);

    return Semantics(
      label: [
        centreLabel,
        centreValue,
        for (final point in points)
          '${point.label}: ${(point.value / (total == 0 ? 1 : total) * 100).round()}%',
      ].join(', '),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _DonutPainter(
                points: points,
                colours: colours,
                track: p.surfaceSunken,
                gap: total == 0 ? 0 : 0.04,
                border: p.outline,
                borderWidth: p.borderWidth,
              ),
              child: Center(
                // scaleDown, not ellipsis: a money total like ৳১৮,৪২,৫০০ is
                // the one thing the centre must not truncate.
                child: Padding(
                  padding: const EdgeInsets.all(Space.sm),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          centreValue,
                          style: context.texts.headlineMedium,
                          maxLines: 1,
                        ),
                        Text(
                          centreLabel,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: context.texts.labelSmall?.copyWith(
                            color: p.onSurfaceMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < points.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.xxs),
                    child: Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: colours[i % colours.length],
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(
                              color: p.outline,
                              width: p.borderWidth,
                            ),
                          ),
                        ),
                        const SizedBox(width: Space.xs),
                        Expanded(
                          child: Text(
                            points[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.labelSmall,
                          ),
                        ),
                        Text(
                          total == 0
                              ? '—'
                              : '${(points[i].value / total * 100).round()}%',
                          style: context.texts.labelSmall?.copyWith(
                            color: p.onSurfaceMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.points,
    required this.colours,
    required this.track,
    required this.gap,
    required this.border,
    required this.borderWidth,
  });

  final List<VizPoint> points;
  final List<Color> colours;
  final Color track;
  final double gap;
  final Color border;
  final double borderWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final stroke = size.width * 0.17;
    final radius = (size.width - stroke) / 2;

    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );

    final total = points.fold<double>(0, (sum, point) => sum + point.value);
    if (total <= 0) return;

    var start = -math.pi / 2;
    for (var i = 0; i < points.length; i++) {
      final sweep = points[i].value / total * math.pi * 2;
      if (sweep <= 0) continue;
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: radius),
        start + gap / 2,
        math.max(sweep - gap, 0.01),
        false,
        Paint()
          ..color = colours[i % colours.length]
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.butt,
      );
      start += sweep;
    }

    // Thin ink rings tie the donut to the rest of the system.
    for (final r in [radius + stroke / 2, radius - stroke / 2]) {
      canvas.drawCircle(
        centre,
        r,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = borderWidth,
      );
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.points != points || old.colours != colours;
}

/// A single rate as a semi-arc: "how good is this one number".
///
/// One gauge per screen. It exists for a fact that is a percentage with a
/// direction — verification, answer rate, stock cover — not for anything the
/// reader must compare with another value.
class Gauge extends StatelessWidget {
  const Gauge({
    super.key,
    required this.value,
    required this.label,
    this.valueText,
    this.size = 150,
    this.accent,
  });

  /// 0..1.
  final double value;
  final String label;
  final String? valueText;
  final double size;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final colour = accent ?? p.primary;
    final clamped = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    final text = valueText ?? '${(clamped * 100).round()}%';

    return Semantics(
      label: '$label, $text',
      child: SizedBox(
        width: size,
        // The readout sits below the arc, not inside it. Insetting it in the
        // bowl collides with the stroke at any text scale — the arc's apex is
        // exactly where the number wants to be.
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: size,
              height: size * 0.52,
              child: CustomPaint(
                painter: _GaugePainter(
                  value: clamped,
                  colour: colour,
                  track: p.surfaceSunken,
                  border: p.outline,
                  borderWidth: p.borderWidth,
                ),
              ),
            ),
            const SizedBox(height: Space.xxs),
            Text(text, style: context.texts.headlineMedium),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.texts.labelSmall?.copyWith(
                color: p.onSurfaceMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.value,
    required this.colour,
    required this.track,
    required this.border,
    required this.borderWidth,
  });

  final double value;
  final Color colour;
  final Color track;
  final Color border;
  final double borderWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.11;
    final radius = (size.width - stroke) / 2;
    final centre = Offset(size.width / 2, size.height - stroke / 2);
    final rect = Rect.fromCircle(center: centre, radius: radius);
    const start = math.pi;
    const sweep = math.pi;

    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );

    if (value > 0) {
      canvas.drawArc(
        rect,
        start,
        sweep * value,
        false,
        Paint()
          ..color = colour
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }

    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth,
    );
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.value != value || old.colour != colour;
}

/// A line with no axis, no labels and no interaction — for inside a KPI tile.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.height = 34,
    this.accent,
  });

  final List<double> values;
  final double height;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (values.isEmpty) return SizedBox(height: height);
    return SizedBox(
      height: height,
      child: CustomPaint(
        painter: _SparkPainter(values: values, colour: accent ?? p.primary),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({required this.values, required this.colour});

  final List<double> values;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final projected = projectSeries(values, size, headroom: 0.18);
    canvas.drawPath(
      seriesPath(projected, size.height),
      Paint()
        ..color = colour
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(projected.last, 3, Paint()..color = colour);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.values != values;
}

/// Seven cells of intensity, one per day: "when does this happen".
///
/// Intensity is relative to the busiest cell, so the strip always shows shape;
/// the absolute values live in the labels.
class HeatStrip extends StatelessWidget {
  const HeatStrip({
    super.key,
    required this.points,
    this.accent,
    this.height = 28,
  });

  final List<VizPoint> points;
  final Color? accent;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (points.isEmpty) return const SizedBox.shrink();
    final colour = accent ?? p.harvest;
    final maxValue = points.fold<double>(
      1,
      (max, pt) => math.max(max, pt.value),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < points.length; i++) ...[
              if (i > 0) const SizedBox(width: Space.xxs),
              Expanded(
                child: Semantics(
                  label: '${points[i].label} ${points[i].value.round()}',
                  child: Container(
                    height: height,
                    decoration: BoxDecoration(
                      color: points[i].value == 0
                          ? p.surfaceSunken
                          : colour.withValues(
                              alpha: 0.20 + 0.75 * (points[i].value / maxValue),
                            ),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: p.outline,
                        width: p.borderWidth,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: Space.xxs),
        Row(
          children: [
            for (var i = 0; i < points.length; i++) ...[
              if (i > 0) const SizedBox(width: Space.xxs),
              Expanded(
                child: Text(
                  points[i].label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: context.texts.labelSmall?.copyWith(
                    color: p.onSurfaceMuted,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
