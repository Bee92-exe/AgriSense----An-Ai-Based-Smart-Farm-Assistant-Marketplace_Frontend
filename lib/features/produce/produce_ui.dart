import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_card.dart';
import '../../data/models/produce.dart';
import '../../l10n/app_localizations.dart';

/// The small pieces both produce screens share.
///
/// Status colours are the app's existing palette rather than new tints, so a lot
/// marked sold reads the same as a completed order elsewhere.

String lotStatusLabel(AppL10n l, String status) => switch (status) {
      'ACTIVE' => l.produceStatusActive,
      'SOLD' => l.produceStatusSold,
      'EXPIRED' => l.produceStatusExpired,
      'WITHDRAWN' => l.produceStatusWithdrawn,
      _ => l.produceStatusActive,
    };

Color lotStatusColor(AppPalette p, String status) => switch (status) {
      'ACTIVE' => p.success,
      'SOLD' => p.primary,
      'EXPIRED' => p.onSurfaceMuted,
      _ => p.onSurfaceMuted,
    };

/// "০1:00" — minutes and seconds left, in the reader's digits.
String timeLeftText(BuildContext context, DateTime target) {
  final f = AppFormat.of(context);
  final seconds = target.difference(DateTime.now()).inSeconds;
  final safe = seconds < 0 ? 0 : seconds;
  String two(int value) =>
      f.number(value).padLeft(2, f.usesBanglaDigits ? '০' : '0');
  return '${two(safe ~/ 60)}:${two(safe % 60)}';
}

/// "০৭:০০" — a session boundary in the reader's own clock.
///
/// The server sends `ends_at` as a UTC instant. Formatting that object directly
/// printed the UTC hour, so a window closing at 15:00 Dhaka read as 09:00; the
/// conversion has to happen before `DateFormat` sees it.
String clockOf(BuildContext context, DateTime? at, {String fallback = '—'}) {
  if (at == null) return fallback;
  return DateFormat.Hm(Localizations.localeOf(context).languageCode)
      .format(at.toLocal());
}

class LotPhoto extends StatelessWidget {
  const LotPhoto({super.key, this.url, this.size = 64});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const radius = BorderRadius.all(Radii.field);

    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        width: size,
        height: size,
        child: url == null || url!.isEmpty
            ? ColoredBox(
                color: p.surfaceSunken,
                child: Icon(
                  Icons.agriculture_rounded,
                  color: p.onSurfaceMuted,
                  size: size * 0.45,
                ),
              )
            : Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => ColoredBox(
                  color: p.surfaceSunken,
                  child: Icon(
                    Icons.agriculture_rounded,
                    color: p.onSurfaceMuted,
                    size: size * 0.45,
                  ),
                ),
              ),
      ),
    );
  }
}

class LotStatusChip extends StatelessWidget {
  const LotStatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = lotStatusColor(p, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: const BorderRadius.all(Radii.chip),
      ),
      child: Text(
        lotStatusLabel(AppL10n.of(context), status),
        style: context.texts.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// The session line at the top of both screens: open until 18:00, or closed
/// until the 06:00 session. The server's window is the only source.
class AuctionBanner extends StatelessWidget {
  const AuctionBanner({super.key, required this.window});

  final AuctionWindow window;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final p = context.palette;
    final open = window.open;
    final tint = open ? p.harvestContainer : p.surfaceSunken;
    final ink = open ? p.onHarvestContainer : p.onSurfaceMuted;

    return AppCard(
      tint: tint,
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        children: [
          Icon(
            open ? Icons.gavel_rounded : Icons.nightlight_round,
            color: p.harvest,
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  open ? l.produceAuctionLive : l.produceAuctionClosed,
                  style: context.texts.titleSmall?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  open
                      ? '${l.produceExpires} ${clockOf(context, window.endsAt)}'
                      : '${l.produceNextSession} ${clockOf(context, window.nextOpenAt)}',
                  style: context.texts.bodySmall?.copyWith(color: ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One completed auction, shown identically in the auction screen and in the
/// orders tab, so a purchase does not look like a different thing in each place.
class CropSaleTile extends StatelessWidget {
  const CropSaleTile({super.key, required this.sale});

  final CropSale sale;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);

    return AppCard(
      child: Row(
        children: [
          LotPhoto(url: sale.imageUrl, size: 56),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(sale.title, style: context.texts.titleSmall),
                Text(
                  '${f.number(sale.quantityMaund)} ${l.produceMaundUnit} • '
                  '${f.taka(sale.ratePerMaund)}/${l.produceMaundUnit}',
                  style: context.texts.bodySmall,
                ),
                if (sale.counterpartyName != null)
                  Text(
                    sale.iAm == 'farmer'
                        ? '${l.produceBoughtBy}: ${sale.counterpartyName}'
                        : '${l.produceFarmerLabel}: ${sale.counterpartyName}'
                        '${sale.counterpartyPhone == null ? '' : ' • ${sale.counterpartyPhone}'}',
                    style: context.texts.labelSmall,
                  ),
              ],
            ),
          ),
          Text(
            f.taka(sale.total),
            style: context.texts.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
