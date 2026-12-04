import 'package:flutter/material.dart';

import '../theme/app_metrics.dart';
import '../theme/app_theme.dart';

/// One "icon · label · value" line.
///
/// The vendor, expert and admin dashboards each put three of these beside their
/// gauge and each had grown a private copy. The copies had already drifted
/// apart, so the line lives here once and every dashboard reads the same
/// rhythm: a small coloured glyph, a quiet label that gives up width first, and
/// the number right-aligned at full weight.
class FactRow extends StatelessWidget {
  const FactRow({
    super.key,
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
