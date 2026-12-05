import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/labels.dart';
import '../../core/widgets/ambience.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_screen.dart';
import '../../core/widgets/states.dart';
import '../../data/models/enums.dart';
import '../../data/models/product.dart';
import '../../data/providers.dart';
import '../produce/produce_ui.dart';
import '../../l10n/app_localizations.dart';

/// Auto-disposed: the farmer leaves this screen to watch a delivery, and coming
/// back must show the status the vendor set while it was closed. A cached
/// provider kept the old list, which read as "the status never updates".
final ordersProvider = FutureProvider.autoDispose<List<Order>>((ref) async {
  return ref.watch(marketRepositoryProvider).orders();
});

/// The farmer's own orders, with the four-step progress the PRD asks for.
///
/// The status pill and the progress line read `Order.status`, the real server
/// state. They deliberately do not read `Order.displayStatus`: that projection
/// used to fold a vendor's acceptance back into `pending`, which pinned the
/// progress bar to its first step after the vendor had already accepted.
/// Reading `status` keeps the card correct whether or not a given backend still
/// applies that fold.
///
/// The farmer's own orders and the harvests they sold at auction.
///
/// A sale is not an order — the farmer is the seller there — so it gets its own
/// tab rather than being forced into the buyer's list. Both are things that
/// happened over the same account, which is why they live together.
class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final orders = ref.watch(ordersProvider);
    final sales = ref.watch(produceSalesProvider);

    return AppScreen(
      title: l.navOrders,
      ambience: AmbienceMood.orders,
      onRefresh: () async {
        ref.invalidate(ordersProvider);
        ref.invalidate(produceSalesProvider);
        // Await the list the farmer is looking at. Awaiting orders while the
        // Sales tab is open ends the indicator before that list has refreshed,
        // and the reverse ordering spins after the visible list is already in.
        try {
          if (_tab == 0) {
            await ref.read(ordersProvider.future);
          } else {
            await ref.read(produceSalesProvider.future);
          }
        } catch (_) {
          // The error state below is the message; stop the spinner.
        }
      },
      actions: [
        IconButton(
          tooltip: l.actionRetry,
          onPressed: () {
            ref.invalidate(ordersProvider);
            ref.invalidate(produceSalesProvider);
          },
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
                label: Text(l.navOrders),
                selected: _tab == 0,
                onSelected: (_) => setState(() => _tab = 0),
              ),
              ChoiceChip(
                label: Text(l.produceMySales),
                selected: _tab == 1,
                onSelected: (_) => setState(() => _tab = 1),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          if (_tab == 0)
            orders.when(
              loading: () => const LoadingState(rows: 3),
              error: (_, _) =>
                  ErrorState(onRetry: () => ref.invalidate(ordersProvider)),
              data: (orders) {
                if (orders.isEmpty) {
                  return EmptyState(
                    icon: Icons.receipt_long_rounded,
                    title: l.stateEmptyTitle,
                    body: l.stateEmptyBody,
                  );
                }
                return Column(
                  children: [
                    for (final order in orders)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Space.xs),
                        child: _OrderCard(order: order),
                      ),
                  ],
                );
              },
            )
          else
            sales.when(
              loading: () => const LoadingState(rows: 3),
              error: (_, _) => ErrorState(
                onRetry: () => ref.invalidate(produceSalesProvider),
              ),
              data: (sales) => sales.isEmpty
                  ? EmptyState(
                      icon: Icons.gavel_rounded,
                      title: l.produceNoSales,
                      body: l.produceEmptyMyLotsBody,
                    )
                  : Column(
                      children: [
                        for (final sale in sales)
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

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);
    final p = context.palette;
    final f = AppFormat.of(context);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The status pill cannot shrink, so the order number has to be able
          // to drop to its own line rather than push the pill off the card.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.xs,
            runSpacing: Space.xxs,
            children: [
              Text(order.orderNo, style: context.texts.titleSmall),
              _StatusPill(status: order.status),
            ],
          ),
          const SizedBox(height: Space.xxs),
          Text(
            '${order.vendor.shopName} · ${f.shortDate(order.createdAt)}',
            style: context.texts.bodySmall?.copyWith(color: p.onSurfaceMuted),
          ),
          const SizedBox(height: Space.xs),
          _OrderProgress(status: order.status),
          const Divider(),
          for (final item in order.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Text(
                    '${f.number(item.quantity)} × ',
                    style: context.texts.bodySmall
                        ?.copyWith(color: p.onSurfaceMuted),
                  ),
                  Expanded(
                    child: Text(
                      item.name,
                      style: context.texts.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(f.taka(item.subtotal), style: context.texts.bodySmall),
                ],
              ),
            ),
          const Divider(),
          Row(
            children: [
              Expanded(
                child: Text(
                  l.orderTotal,
                  style: context.texts.bodyMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: Space.xs),
              Text(f.taka(order.totalAmount), style: context.texts.titleSmall),
            ],
          ),
          // Ordered via voice is worth surfacing: it is one of the things the
          // pilot report measures.
          if (order.placedVia == InputMode.voice) ...[
            const SizedBox(height: Space.xxs),
            Row(
              children: [
                Icon(Icons.mic_rounded, size: 16, color: p.onSurfaceMuted),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    l.voiceMicLabel,
                    style: context.texts.bodySmall
                        ?.copyWith(color: p.onSurfaceMuted),
                  ),
                ),
              ],
            ),
          ],
          if (order.canCancel) ...[
            const SizedBox(height: Space.xs),
            OutlinedButton(
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: Text(l.orderCancelTitle),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                        child: Text(l.actionCancel),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                        child: Text(l.actionConfirm),
                      ),
                    ],
                  ),
                );
                if (confirmed != true) return;
                try {
                  await ref.read(marketRepositoryProvider).cancelOrder(order.id);
                  ref.invalidate(ordersProvider);
                } catch (_) {
                  // Only `pending` orders can be cancelled; the server rejects
                  // anything else with `invalid_transition`.
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l.orderCannotCancel)),
                    );
                  }
                }
              },
              child: Text(l.actionCancel),
            ),
          ],
        ],
      ),
    );
  }
}

/// The four steps an order walks, with the reached ones filled. Rejected and
/// cancelled orders have no path, so they show none rather than a bar stuck at
/// step one.
class _OrderProgress extends StatelessWidget {
  const _OrderProgress({required this.status});

  final OrderStatus status;

  static const _steps = [
    OrderStatus.pending,
    OrderStatus.confirmed,
    OrderStatus.shipped,
    OrderStatus.delivered,
  ];

  @override
  Widget build(BuildContext context) {
    final index = _steps.indexOf(status);
    if (index < 0) return const SizedBox.shrink();
    final l = AppL10n.of(context);
    final p = context.palette;

    // Four labelled columns could not hold Bangla status text at phone width:
    // the old fixed 56dp columns clipped it to "অপে...", and once the columns
    // shared the row evenly the labels overhung into their neighbours. The dots
    // now carry no text; the current step is spelled out once below the track,
    // where a full line is available.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final inset = constraints.maxWidth / (_steps.length * 2);
            return Stack(
              children: [
                Positioned(
                  left: inset,
                  right: inset,
                  top: 9,
                  child: Container(height: 2, color: p.surfaceSunken),
                ),
                if (index > 0)
                  Positioned(
                    left: inset,
                    right: inset,
                    top: 9,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: index / (_steps.length - 1),
                        child: Container(height: 2, color: p.primary),
                      ),
                    ),
                  ),
                Row(
                  children: [
                    for (var i = 0; i < _steps.length; i++)
                      Expanded(
                        child: Center(
                          child: Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i <= index ? p.primary : p.surfaceSunken,
                              border: Border.all(
                                color: i <= index ? p.primary : p.outline,
                              ),
                            ),
                            child: i <= index
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 12,
                                    color: p.onPrimary,
                                  )
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
        const SizedBox(height: Space.xs),
        Row(
          children: [
            Expanded(
              child: Text(
                _steps[index].label(l),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.labelLarge?.copyWith(
                  color: p.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: Space.xs),
            Text(
              l.orderStepProgress(index + 1, _steps.length),
              style: context.texts.labelSmall?.copyWith(color: p.onSurfaceMuted),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = AppL10n.of(context);

    final (foreground, background) = switch (status) {
      OrderStatus.delivered => (p.severityLow, p.severityLowContainer),
      OrderStatus.rejected ||
      OrderStatus.cancelled =>
        (p.severityUrgent, p.severityUrgentContainer),
      OrderStatus.shipped => (p.severityMedium, p.severityMediumContainer),
      _ => (p.onSurfaceMuted, p.surfaceSunken),
    };

    return Semantics(
      label: status.label(l),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.xs, vertical: 4),
        decoration: BoxDecoration(
          color: background,
          borderRadius: Radii.chipAll,
          border: Border.all(color: foreground, width: p.borderWidth),
        ),
        child: Text(
          status.label(l),
          style: context.texts.labelSmall?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
