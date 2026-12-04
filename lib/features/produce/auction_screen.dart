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
class AuctionScreen extends ConsumerStatefulWidget {
  const AuctionScreen({super.key});

  @override
  ConsumerState<AuctionScreen> createState() => _AuctionScreenState();
}

class _AuctionScreenState extends ConsumerState<AuctionScreen> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Repaints the countdowns; the prices themselves come from the feed, which
    // is refreshed after a bid and when the vendor pulls to refresh.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(auctionFeedProvider);
    ref.invalidate(produceSalesProvider);
    await ref.read(auctionFeedProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final feed = ref.watch(auctionFeedProvider);
    final sales = ref.watch(produceSalesProvider);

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
      child: feed.when(
        loading: () => const LoadingState(rows: 3),
        error: (_, _) => ErrorState(onRetry: _refresh),
        data: (feed) => RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.only(bottom: Space.xl),
            children: [
              AuctionBanner(window: feed.window),
              const SizedBox(height: Space.md),
              if (feed.lots.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.lg),
                  child: EmptyState(
                    icon: Icons.gavel_outlined,
                    title: l.produceNoLots,
                    body: l.produceNoLotsBody,
                  ),
                )
              else
                for (final lot in feed.lots)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.sm),
                    child: _AuctionLotCard(
                      lot: lot,
                      open: feed.window.open,
                      onBid: () => _openBidSheet(lot),
                    ),
                  ),
              const SizedBox(height: Space.lg),
              Text(l.produceMyPurchases, style: context.texts.titleSmall),
              const SizedBox(height: Space.xs),
              sales.when(
                loading: () => const Skeleton(height: 72),
                error: (_, _) => const SizedBox.shrink(),
                data: (sales) => sales.isEmpty
                    ? Text(
                        l.produceNoSales,
                        style: context.texts.bodySmall?.copyWith(
                          color: context.palette.onSurfaceMuted,
                        ),
                      )
                    : Column(
                        children: [
                          for (final sale in sales)
                            Padding(
                              padding: const EdgeInsets.only(bottom: Space.xs),
                              child: _SaleTile(sale: sale),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openBidSheet(CropLot lot) async {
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
    final closing = lot.bidClosesAt != null &&
        lot.bidClosesAt!.isAfter(DateTime.now());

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
                      lot.hasBid ? l.produceCurrentBid : l.produceAsking,
                      style: context.texts.labelSmall?.copyWith(
                        color: p.onSurfaceMuted,
                      ),
                    ),
                    Text(
                      f.taka(lot.effectiveRate),
                      style: context.texts.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: lot.hasBid ? p.success : p.onSurface,
                      ),
                    ),
                    Text(
                      '${f.number(lot.bidsCount)} ${l.produceBidsCount}',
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
          AppButton(
            label: l.produceBid,
            onPressed: open ? onBid : null,
            icon: Icons.gavel_rounded,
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
      await ref.read(produceRepositoryProvider).placeBid(
            lotId: widget.lot.id,
            amountPerMaund: amount,
          );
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
            style: context.texts.labelSmall?.copyWith(color: p.onSurfaceMuted),
          ),
        ],
      ),
    );
  }
}

class _SaleTile extends StatelessWidget {
  const _SaleTile({required this.sale});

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
                        : '${l.produceFarmerLabel}: ${sale.counterpartyName}',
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
