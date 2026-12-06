import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_metrics.dart';
import '../theme/app_theme.dart';
import 'viz_kit.dart';

/// A trend over time: filled area, a line, and one highlighted point.
///
/// The question it answers is "is this going up or down", so the shape matters
/// more than exact values; the exact value is stated once, in [headline].
class TrendChart extends StatelessWidget {
  const TrendChart({
    super.key,
    required this.points,
    this.height = 132,
    this.accent,
    this.headline,
    this.trailing,
    this.emptyLabel = '—',
    this.highlightLast = true,
  });

  final List<VizPoint> points;
  final double height;
  final Color? accent;
  final String? headline;
  final Widget? trailing;
  final String emptyLabel;
  final bool highlightLast;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final colour = accent ?? p.primary;

    if (points.isEmpty) {
      return VizEmpty(label: emptyLabel, height: height);
    }

    final last = points.last;

    return Semantics(
      label: [?headline, '${last.label}: ${shortValue(last.value)}'].join(', '),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (headline != null || trailing != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (headline != null)
                    Expanded(
                      child: Text(
                        headline!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.titleSmall,
                      ),
                    ),
                  // Loose, not fixed: at 320dp with Bangla at 1.3x the trailing
                  // caption and the headline together exceed the row.
                  if (trailing != null)
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: trailing!,
                      ),
                    ),
                ],
              ),
            ),
          SizedBox(
            height: height,
            child: CustomPaint(
              painter: _TrendPainter(
                values: [for (final point in points) point.value],
                colour: colour,
                grid: chartGrid(p),
                surface: p.surface,
                highlightLast: highlightLast,
                highContrast: context.isHighContrast,
              ),
            ),
          ),
          const SizedBox(height: Space.xxs),
          Row(
            children: [
              for (var i = 0; i < points.length; i++)
                Expanded(
                  child: Text(
                    // Every other label on a dense series, so a 30-day chart
                    // does not turn its axis into a smear.
                    points.length > 8 && i.isOdd ? '' : points[i].label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: context.texts.labelSmall?.copyWith(
                      color: p.onSurfaceMuted,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.values,
    required this.colour,
    required this.grid,
    required this.surface,
    required this.highlightLast,
    required this.highContrast,
  });

  final List<double> values;
  final Color colour;
  final Color grid;
  final Color surface;
  final bool highlightLast;
  final bool highContrast;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;

    // Three rules give the eye a horizon without a full grid.
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      paintRule(
        canvas,
        Offset(0, y),
        Offset(size.width, y),
        grid,
        dashed: true,
      );
    }

    final projected = projectSeries(values, size);
    final line = seriesPath(projected, size.height);
    final area = seriesPath(projected, size.height, filled: true);

    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colour.withValues(alpha: highContrast ? 0.32 : 0.26),
            colour.withValues(alpha: 0.02),
          ],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      line,
      Paint()
        ..color = colour
        ..strokeWidth = highContrast ? 3.5 : 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );

    if (highlightLast) {
      final end = projected.last;
      // A surface-coloured disc under the dot keeps it legible where the area
      // fill is at its densest.
      canvas.drawCircle(end, highContrast ? 7 : 6, Paint()..color = surface);
      canvas.drawCircle(end, highContrast ? 4.5 : 3.5, Paint()..color = colour);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      !listEquals(values, old.values) ||
      colour != old.colour ||
      highlightLast != old.highlightLast;

  @override
  bool hitTest(Offset position) => false;
}

bool listEquals(List<double> a, List<double> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// A single bar series. The tallest bar sets the scale; the selected one is
/// filled, the rest are tinted, so the eye lands on "today" first.
class VizBarChart extends StatelessWidget {
  const VizBarChart({
    super.key,
    required this.points,
    this.height = 120,
    this.accent,
    this.selectedIndex,
    this.valueLabel,
    this.emptyLabel = '—',
    this.showAllValues = false,
    this.labelMaxLines = 1,
  });

  final List<VizPoint> points;
  final double height;
  final Color? accent;
  final int? selectedIndex;
  final String Function(VizPoint point)? valueLabel;
  final String emptyLabel;

  /// Print the value over every bar instead of only over [selectedIndex].
  ///
  /// A trend chart can state its number once, because the shape is the point.
  /// A price board cannot: every bar is a separate fact the reader came for, so
  /// hiding three of the four behind a highlight would answer nothing.
  final bool showAllValues;

  /// Two lines for long Bangla crop names, which clip to nothing at four
  /// bars across a 320dp screen.
  final int labelMaxLines;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (points.isEmpty) return VizEmpty(label: emptyLabel, height: height);

    final colour = accent ?? p.primary;
    final maxValue = points.fold<double>(
      1,
      (max, pt) => math.max(max, pt.value),
    );
    final selected = selectedIndex ?? points.length - 1;

    // The value label sits above each bar, and its height grows with the reader's
    // text scale. A fixed 30 dp reserve overflowed at 1.3x.
    final labelReserve = MediaQuery.textScalerOf(context).scale(30);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < points.length; i++) ...[
                if (i > 0) const SizedBox(width: Space.xxs),
                Expanded(
                  child: Semantics(
                    label:
                        '${points[i].label} ৳ ${shortValue(points[i].value)}',
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (valueLabel != null &&
                            (showAllValues || i == selected))
                          Text(
                            valueLabel!(points[i]),
                            maxLines: 1,
                            style: context.texts.labelSmall?.copyWith(
                              color: colour,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        const SizedBox(height: 2),
                        TweenAnimationBuilder(
                          tween: Tween<double>(begin: 0, end: 1),
                          duration: Motion.base,
                          curve: Curves.easeOutCubic,
                          builder: (context, t, _) => ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                            child: Container(
                              key: ValueKey('viz-bar-$i'),
                              // Reserve scales with the label it holds; the old fixed 30dp
                              // overflowed at 16sp Bangla and at 1.3x text scale.
                              height: math.max(
                                8,
                                (height - labelReserve) *
                                    (points[i].value / maxValue) *
                                    t,
                              ),
                              decoration: BoxDecoration(
                                color: i == selected
                                    ? colour
                                    : colour.withValues(alpha: 0.24),
                                border: Border.all(
                                  color: p.outline,
                                  width: p.borderWidth,
                                ),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(6),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.xxs),
        Container(height: p.borderWidth, color: p.outline),
        const SizedBox(height: Space.xxs),
        Row(
          children: [
            for (var i = 0; i < points.length; i++) ...[
              if (i > 0) const SizedBox(width: Space.xxs),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      points[i].label,
                      textAlign: TextAlign.center,
                      maxLines: labelMaxLines,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.labelSmall?.copyWith(
                        color: i == selected ? p.onSurface : p.onSurfaceMuted,
                      ),
                    ),
                    if (points[i].caption != null)
                      Text(
                        points[i].caption!,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        // No `fontSize` override: DESIGN.md puts 16 as the
                        // floor for user-facing text, and a shop name is.
                        style: context.texts.labelSmall?.copyWith(
                          color: p.onSurfaceMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
