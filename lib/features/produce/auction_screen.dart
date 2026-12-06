import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_screen.dart';
import '../../core/widgets/states.dart';
import '../../data/models/produce.dart';
import '../../data/providers.dart';
import '../../data/repositories/auth_repository.dart';
import '../../l10n/app_localizations.dart';
import 'produce_ui.dart';

/// ফসলের নিলাম — the vendor side.
///
/// A lot closes sixty seconds after its highest bid, and every higher bid starts
/// that minute again. The card counts down from the server's `bid_closes_at`, so
/// two phones watching the same lot see the same number.
///
/// The page refreshes itself. It used to repaint only its countdowns, which
/// meant a lot that had already sold stayed on screen with a live bid button
/// until somebody pulled the list — the server had answered correctly and the
/// client never asked again. A short poll keeps the grid honest, and the last
/// day's sales sit underneath the open lots so the closing price is visible
/// instead of the lot vanishing.
class AuctionScreen extends ConsumerStatefulWidget {
  const AuctionScreen({super.key});

  @override
  ConsumerState<AuctionScreen> createState() => _AuctionScreenState();
}

class _AuctionScreenState extends ConsumerState<AuctionScreen> {
  Timer? _ticker;
  Timer? _poll;

  /// 0 — lots still open plus the day's sales, 1 — the archive.
  int _tab = 0;

  /// Long enough not to hammer the API, short enough that a lot which closed
  /// while the page was open is gone before anyone taps it.
  static const _pollInterval = Duration(seconds: 15);

  @override
  void initState() {
    super.initState();
    // Repaints the countdowns; the prices themselves come from the feed.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _poll = Timer.periodic(_pollInterval, (_) {
      if (!mounted || _tab != 0) return;
      // Not while a request is still in flight. Invalidating discards the
      // pending result, so a feed slower than the poll interval would be
      // restarted every fifteen seconds and never finish — the grid would sit on
      // its first load forever.
      // Each provider is guarded on its own. The feed can come back in a second
      // while the purchases take twenty-five, and a shared guard would either
      // restart the slow one or hold back the fast one.
      if (!ref.read(auctionFeedProvider).isLoading) {
        // No `await` here on purpose: the new value arrives through the provider,
        // and the previous one stays on screen until it does.
        ref.invalidate(auctionFeedProvider);
      }
      // The purchase list too. A lot won while this screen is open turns up in
      // the grid as sold, but "crops I bought" is a separate read — without this
      // it stayed empty until the vendor pulled to refresh.
      if (!ref.read(produceSalesProvider).isLoading) {
        ref.invalidate(produceSalesProvider);
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(produceSalesProvider);
    if (_tab == 0) {
      ref.invalidate(auctionFeedProvider);
      await ref.read(auctionFeedProvider.future);
    } else {
      ref.invalidate(auctionHistoryProvider);
      await ref.read(auctionHistoryProvider.future);
    }
  }

  void _selectTab(int tab) {
    setState(() => _tab = tab);
    // The archive is fetched when it is opened, not polled in the background.
    if (tab == 1) ref.invalidate(auctionHistoryProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);

    return AppScreen(
      title: l.produceAuction,
      // The page owns its scrolling: the lot list uses a ListView so pull-to-
      // refresh and the pinned bottom bar behave.
      scrollable: false,
      actions: [
        IconButton(
          tooltip: l.actionRetry,
          onPressed: _refresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Space.xs,
            children: [
              ChoiceChip(
                label: Text(l.produceLiveTab),
                selected: _tab == 0,
                onSelected: (_) => _selectTab(0),
              ),
              ChoiceChip(
                label: Text(l.produceHistoryTab),
                selected: _tab == 1,
                onSelected: (_) => _selectTab(1),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          // Deliberately not `const`: the one-second ticker rebuilds this widget
          // to move the countdowns, and an identical const child is skipped by
          // the framework, which left every clock frozen between polls.
          Expanded(child: _tab == 0 ? _LiveGrid() : const _HistoryGrid()),
        ],
      ),
    );
  }
}

/// Open lots, then the ones sold in the last day, then the vendor's purchases.
class _LiveGrid extends ConsumerWidget {
  const _LiveGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);
    final feed = ref.watch(auctionFeedProvider);
    final sales = ref.watch(produceSalesProvider);

    Future<void> refresh() async {
      ref.invalidate(auctionFeedProvider);
      ref.invalidate(produceSalesProvider);
      await ref.read(auctionFeedProvider.future);
    }

    // `hasValue` stays true while a poll is in flight, so the grid keeps its
    // rows instead of flashing the skeleton every fifteen seconds.
    if (!feed.hasValue) {
      return feed.hasError
          ? ErrorState(onRetry: () => ref.invalidate(auctionFeedProvider))
          : const LoadingState(rows: 3);
    }

    final data = feed.requireValue;

    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.only(bottom: Space.xl),
        children: [
          AuctionBanner(window: data.window),
          const SizedBox(height: Space.md),
          if (data.lots.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.lg),
              child: EmptyState(
                icon: Icons.gavel_outlined,
                title: l.produceNoLots,
                body: l.produceNoLotsBody,
              ),
            )
          else
            for (final lot in data.lots)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: _AuctionLotCard(
                  lot: lot,
                  open: data.window.open,
                  onBid: () => _openBidSheet(context, ref, lot),
                ),
              ),
          const SizedBox(height: Space.lg),
          Text(l.produceMyPurchases, style: context.texts.titleSmall),
          const SizedBox(height: Space.xs),
          sales.when(
            loading: () => const Skeleton(height: 72),
            error: (_, _) => const SizedBox.shrink(),
            data: (rows) => rows.isEmpty
                ? Text(
                    l.produceNoSales,
                    style: context.texts.bodySmall?.copyWith(
                      color: context.palette.onSurfaceMuted,
                    ),
                  )
                : Column(
                    children: [
                      for (final sale in rows)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.xs),
                          child: CropSaleTile(sale: sale),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Everything that has left the live grid: sold more than a day ago, expired,
/// or withdrawn.
class _HistoryGrid extends ConsumerWidget {
  const _HistoryGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);
    final history = ref.watch(auctionHistoryProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(auctionHistoryProvider);
        await ref.read(auctionHistoryProvider.future);
      },
      child: history.when(
        loading: () => const LoadingState(rows: 3),
        error: (_, _) => ErrorState(
          onRetry: () => ref.invalidate(auctionHistoryProvider),
        ),
        data: (lots) => lots.isEmpty
            ? ListView(
                // A ListView so the empty state can still be pulled to refresh,
                // and always scrollable so it can be: the default physics
                // disables dragging when the content fits, and the indicator
                // then never appears.
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: Space.xl),
                  EmptyState(
                    icon: Icons.history_rounded,
                    title: l.produceHistoryEmpty,
                    body: l.produceHistoryEmptyBody,
                  ),
                ],
              )
            : ListView(
                // Same reason: a short archive must still be draggable, or the
                // pull gesture does nothing.
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: Space.xl),
                children: [
                  for (final lot in lots)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.sm),
                      child: _HistoryLotCard(lot: lot),
                    ),
                ],
              ),
      ),
    );
  }
}

Future<void> _openBidSheet(
  BuildContext context,
  WidgetRef ref,
  CropLot lot,
) async {
  final placed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _BidSheet(lot: lot),
  );
  if (placed == true) {
    ref.invalidate(auctionFeedProvider);
    ref.invalidate(produceSalesProvider);
  }
}

class _AuctionLotCard extends StatelessWidget {
  const _AuctionLotCard({
    required this.lot,
    required this.open,
    required this.onBid,
  });

  final CropLot lot;
  final bool open;
  final VoidCallback onBid;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;
    final sold = lot.isSold;
    final closing =
        lot.bidClosesAt != null && lot.bidClosesAt!.isAfter(DateTime.now());

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LotPhoto(url: lot.imageUrl, size: 80),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lot.title, style: context.texts.titleSmall),
                    if (lot.farmerName != null)
                      Text(
                        lot.farmerName!,
                        style: context.texts.bodySmall?.copyWith(
                          color: p.onSurfaceMuted,
                        ),
                      ),
                    const SizedBox(height: Space.xxs),
                    Text(
                      '${lot.district} • ${f.number(lot.quantityMaund, decimals: lot.quantityMaund % 1 == 0 ? 0 : 1)} ${l.produceMaundUnit}',
                      style: context.texts.bodySmall?.copyWith(
                        color: p.onSurfaceMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (sold) LotStatusChip(status: lot.status),
            ],
          ),
          const SizedBox(height: Space.sm),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sold
                          ? l.produceSoldPrice
                          : (lot.hasBid
                              ? l.produceCurrentBid
                              : l.produceAsking),
                      style: context.texts.labelSmall?.copyWith(
                        color: p.onSurfaceMuted,
                      ),
                    ),
                    Text(
                      f.taka(lot.effectiveRate),
                      style: context.texts.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: sold
                            ? p.primary
                            : (lot.hasBid ? p.success : p.onSurface),
                      ),
                    ),
                    Text(
                      sold
                          ? [
                              if (lot.buyerName != null)
                                '${l.produceBoughtBy}: ${lot.buyerName}',
                              if (lot.soldAt != null)
                                f.relative(lot.soldAt!),
                            ].join(' · ')
                          : '${f.number(lot.bidsCount)} ${l.produceBidsCount}',
                      style: context.texts.labelSmall?.copyWith(
                        color: p.onSurfaceMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (closing)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.xs,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.errorContainer,
                    borderRadius: const BorderRadius.all(Radii.chip),
                  ),
                  child: Text(
                    '${l.produceClosesIn} ${timeLeftText(context, lot.bidClosesAt!)}',
                    style: context.texts.labelMedium?.copyWith(
                      color: p.onErrorContainer,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.sm),
          // A sold lot has no bid to place, so the button is replaced rather
          // than left dimmed: a disabled button still reads as "not yet".
          if (sold)
            _SoldFooter(lot: lot)
          else
            AppButton(
              label: open ? l.produceBid : l.produceBidClosed,
              onPressed: open ? onBid : null,
              icon: Icons.gavel_rounded,
            ),
        ],
      ),
    );
  }
}

/// The closing line of a sold card: what it fetched, and from whom if the
/// server shared that with this viewer.
class _SoldFooter extends StatelessWidget {
  const _SoldFooter({required this.lot});

  final CropLot lot;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.xs,
      ),
      decoration: BoxDecoration(
        color: p.primaryContainer,
        borderRadius: const BorderRadius.all(Radii.field),
        border: Border.all(color: p.outline, width: p.borderWidth),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle_rounded, size: 18, color: p.primary),
          const SizedBox(width: Space.xxs),
          Expanded(
            child: Text(
              lot.soldAt == null
                  ? l.produceStatusSold
                  : '${l.produceSoldOn} · ${f.shortDate(lot.soldAt!)}',
              style: context.texts.bodySmall?.copyWith(
                color: p.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            f.taka(lot.totalAt(lot.effectiveRate)),
            style: context.texts.labelLarge?.copyWith(
              color: p.onPrimaryContainer,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// One archived lot: what it was, how it ended, and for how much if it sold.
class _HistoryLotCard extends StatelessWidget {
  const _HistoryLotCard({required this.lot});

  final CropLot lot;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;
    final when = lot.soldAt ?? lot.expiresAt;

    return AppCard(
      child: Row(
        children: [
          LotPhoto(url: lot.imageUrl, size: 56),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(lot.title, style: context.texts.titleSmall),
                Text(
                  '${lot.district} • ${f.number(lot.quantityMaund)} ${l.produceMaundUnit} • '
                  '${f.shortDate(when)}',
                  style: context.texts.bodySmall?.copyWith(
                    color: p.onSurfaceMuted,
                  ),
                ),
                if (lot.isSold && lot.buyerName != null)
                  Text(
                    '${l.produceBoughtBy}: ${lot.buyerName}',
                    style: context.texts.labelSmall?.copyWith(
                      color: p.onSurfaceMuted,
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              LotStatusChip(status: lot.status),
              const SizedBox(height: Space.xxs),
              if (lot.isSold)
                Text(
                  f.taka(lot.effectiveRate),
                  style: context.texts.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The bid form. Every accepted bid resets the lot's minute, so the sheet says
/// so plainly instead of showing a deadline the bidder would have to work out.
class _BidSheet extends ConsumerStatefulWidget {
  const _BidSheet({required this.lot});

  final CropLot lot;

  @override
  ConsumerState<_BidSheet> createState() => _BidSheetState();
}

class _BidSheetState extends ConsumerState<_BidSheet> {
  late final TextEditingController _amount;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final floor = widget.lot.effectiveRate;
    final opening = widget.lot.askingPricePerMaund > floor
        ? widget.lot.askingPricePerMaund
        : floor + 50;
    _amount = TextEditingController(text: '$opening');
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int? get _parsed => int.tryParse(_amount.text.trim());

  Future<void> _submit() async {
    final l = AppL10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final amount = _parsed;
    if (amount == null || amount < widget.lot.askingPricePerMaund) {
      setState(() => _error = l.produceBidTooLow);
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      await ref
          .read(produceRepositoryProvider)
          .placeBid(lotId: widget.lot.id, amountPerMaund: amount);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l.produceBidDone)));
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message(Localizations.localeOf(context).languageCode);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = l.stateErrorBody);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;
    final amount = _parsed ?? 0;

    return Padding(
      padding: EdgeInsets.only(
        left: Space.md,
        right: Space.md,
        bottom: MediaQuery.of(context).viewInsets.bottom + Space.lg,
      ),
      // Scrollable: the keyboard takes half of a short screen, and a fixed
      // column pushed the submit button out of reach behind it.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.lot.title, style: context.texts.titleSmall),
            const SizedBox(height: Space.xxs),
            Text(
              '${l.produceCurrentBid}: ${f.taka(widget.lot.effectiveRate)} / ${l.produceMaundUnit}',
              style: context.texts.bodySmall?.copyWith(color: p.onSurfaceMuted),
            ),
            const SizedBox(height: Space.sm),
            TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              enabled: !_sending,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l.produceBidAmount,
                suffixText: '৳/${l.produceMaundUnit}',
              ),
            ),
            const SizedBox(height: Space.xs),
            Wrap(
              spacing: Space.xs,
              children: [
                for (final step in const [50, 100, 200])
                  ActionChip(
                    label: Text('+${f.number(step)}'),
                    onPressed: _sending
                        ? null
                        : () => setState(() {
                            _amount.text =
                                '${(widget.lot.effectiveRate + step)}';
                          }),
                  ),
              ],
            ),
            const SizedBox(height: Space.sm),
            Text(
              '${l.produceTotal}: ${f.taka((widget.lot.quantityMaund * amount).round())}',
              style: context.texts.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: Space.xs),
              Text(
                _error!,
                style: context.texts.bodySmall?.copyWith(color: p.error),
              ),
            ],
            const SizedBox(height: Space.md),
            AppButton(
              label: l.produceBidSubmit,
              onPressed: _sending ? null : _submit,
              isLoading: _sending,
            ),
            const SizedBox(height: Space.xs),
            Text(
              l.produceBidWindowNote,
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
