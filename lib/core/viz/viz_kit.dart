import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_metrics.dart';
import '../theme/app_theme.dart';

/// One labelled value. The chart widgets take these rather than raw doubles so
/// a caller cannot pass labels and values of different lengths.
@immutable
class VizPoint {
  const VizPoint(this.label, this.value, {this.caption});

  final String label;
  final double value;

  /// Optional per-point note, used by the bar chart's selected bar.
  final String? caption;
}

/// The series palette, in a fixed order.
///
/// Two charts on one screen must never disagree about what a colour means, so
/// nothing picks colours on its own: index into this list.
List<Color> chartSeries(AppPalette p) => [
  p.primary,
  p.harvest,
  p.success,
  p.aiAccent,
  p.info,
];

/// The translucent grid the painters draw behind a series.
Color chartGrid(AppPalette p) => p.outline.withValues(alpha: 0.12);

/// Formats a value for an axis. Short by design: Bangla at 16sp on a 390dp
/// screen fits about six glyphs before a week label has to shrink.
String shortValue(double value) {
  if (value.abs() >= 10000000) {
    return '${(value / 10000000).toStringAsFixed(1)}কো';
  }
  if (value.abs() >= 100000) {
    return '${(value / 100000).toStringAsFixed(1)}লা';
  }
  if (value.abs() >= 1000) {
    return '${(value / 1000).toStringAsFixed(value >= 10000 ? 0 : 1)}হা';
  }
  return value.round().toString();
}

/// A rounded, filled area path for a series.
///
/// Kept here rather than in each painter: the curve quality is part of the
/// identity, and two slightly different curves would read as two systems.
Path seriesPath(List<Offset> points, double baseline, {bool filled = false}) {
  final path = Path();
  if (points.isEmpty) return path;

  path.moveTo(points.first.dx, points.first.dy);
  for (var i = 1; i < points.length; i++) {
    final previous = points[i - 1];
    final current = points[i];
    final midX = (previous.dx + current.dx) / 2;
    path.cubicTo(midX, previous.dy, midX, current.dy, current.dx, current.dy);
  }

  if (filled) {
    path.lineTo(points.last.dx, baseline);
    path.lineTo(points.first.dx, baseline);
    path.close();
  }
  return path;
}

/// Maps values onto a canvas box, with a little headroom above the peak so the
/// line never touches the card edge.
List<Offset> projectSeries(
  List<double> values,
  Size size, {
  double headroom = 0.14,
}) {
  if (values.isEmpty) return const [];
  final maxValue = values.reduce(math.max);
  final minValue = values.reduce(math.min);
  final span = math.max(maxValue - minValue, 1e-9);
  // A flat series should sit in the middle rather than on the floor.
  final flat = maxValue == minValue;
  final usable = size.height * (1 - headroom);

  return [
    for (var i = 0; i < values.length; i++)
      Offset(
        values.length == 1
            ? size.width / 2
            : size.width * i / (values.length - 1),
        flat
            ? size.height - usable / 2
            : size.height - ((values[i] - minValue) / span) * usable,
      ),
  ];
}

/// A hairline between two points, drawn in the outline colour so every chart
/// shares the rule weight of the rest of the app.
void paintRule(
  Canvas canvas,
  Offset from,
  Offset to,
  Color color, {
  double width = 1,
  bool dashed = false,
}) {
  final paint = Paint()
    ..color = color
    ..strokeWidth = width
    ..style = PaintingStyle.stroke;

  if (!dashed) {
    canvas.drawLine(from, to, paint);
    return;
  }

  const dash = 4.0;
  const gap = 4.0;
  final total = (to - from).distance;
  if (total <= 0) return;
  final direction = (to - from) / total;
  var travelled = 0.0;
  while (travelled < total) {
    final end = math.min(travelled + dash, total);
    canvas.drawLine(
      from + direction * travelled,
      from + direction * end,
      paint,
    );
    travelled = end + gap;
  }
}

/// The stand-in every chart uses when it has nothing to show. A chart with no
/// data must not look broken; it must look empty on purpose.
class VizEmpty extends StatelessWidget {
  const VizEmpty({super.key, required this.label, this.height = 120});

  final String label;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: height,
      child: Center(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: context.texts.bodySmall?.copyWith(color: p.onSurfaceMuted),
        ),
      ),
    );
  }
}

/// Shared padding for a chart inside a card.
const EdgeInsets vizPadding = EdgeInsets.all(Space.sm);
