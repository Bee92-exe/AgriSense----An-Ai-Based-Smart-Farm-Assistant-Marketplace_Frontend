import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/session_provider.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/labels.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_screen.dart';
import '../../core/widgets/states.dart';
import '../../data/models/enums.dart';
import '../../data/models/growth.dart';
import '../../data/models/ops.dart';
import '../../data/models/product.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';
import '../staff/staff_design.dart';
import '../staff/staff_profile_screen.dart';
import '../staff/staff_widgets.dart';
import 'admin_news_screens.dart';
import 'admin_providers.dart';
import 'admin_screens.dart';
import 'admin_snapshot.dart';

final adminTabProvider = Provider<ValueNotifier<int>>((ref) {
  final notifier = ValueNotifier<int>(0);
  ref.onDispose(notifier.dispose);
  return notifier;
});

final adminOverviewProvider = FutureProvider<AdminOverview>(
  (ref) async => ref.watch(adminRepositoryProvider).overview(),
);

final adminProductsProvider = FutureProvider<List<AdminProduct>>(
  (ref) async => ref.watch(adminRepositoryProvider).products(),
);

final adminOrdersProvider = FutureProvider<List<Order>>(
  (ref) async => ref.watch(adminRepositoryProvider).allOrders(),
);

/// The auction on the monitor: live lots, today's settlements, and the lots
/// nobody has bid on yet.
final adminAuctionProvider = FutureProvider<AdminAuction>(
  (ref) async => ref.watch(adminRepositoryProvider).auction(),
);

class AdminHomeScreen extends ConsumerWidget {
  const AdminHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;
    final user = ref.watch(currentUserProvider);
    final overview = ref.watch(adminOverviewProvider);
    final vendors = ref.watch(adminVendorsProvider('pending'));
    final users = ref.watch(adminUsersProvider(
      (query: '', role: null, status: AccountStatus.pending),
    ));
    final logs = ref.watch(adminLogsProvider(null));
    final tab = ref.watch(adminTabProvider);

    if (user == null) {
      return const Scaffold(body: LoadingState(rows: 3));
    }

    final approvalsFailed = vendors.hasError || users.hasError;
    final pendingCount = (vendors.value?.length ?? 0) +
        (users.value?.length ?? 0);
    return AppScreen(
      title: l.adminOverview,
      showBack: false,
      header: StaffHero(
        eyebrow: l.adminConsoleEyebrow,
        title: user.name,
        subtitle: l.adminConsoleSubtitle,
        initials: user.initials,
        icon: Icons.admin_panel_settings_rounded,
        onAvatarTap: () => tab.value = 4,
        actions: [
          IconButton(
            tooltip: l.actionRetry,
            onPressed: () {
              ref.invalidate(adminOverviewProvider);
              ref.invalidate(adminVendorsProvider);
              ref.invalidate(adminUsersProvider);
              ref.invalidate(adminLogsProvider);
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        footer: Builder(
          builder: (context) {
            final ink = p.onPrimary;
            // A Wrap, not a Row: the count and the 24-hour promise are both
            // long Bangla strings and cannot share a line at 320dp.
            return Wrap(
              spacing: 6,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  approvalsFailed
                      ? Icons.error_outline_rounded
                      : pendingCount == 0
                          ? Icons.check_circle_rounded
                          : Icons.pending_actions_rounded,
                  size: 18,
                  color: ink,
                ),
                Text(
                  approvalsFailed
                      ? l.adminApprovalsUnavailable
                      : pendingCount == 0
                          ? l.adminAllClear
                          : l.adminPendingApprovalsCount(f.number(pendingCount)),
                  style: context.texts.labelLarge?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  l.adminReviewWithin24h,
                  style: context.texts.labelSmall?.copyWith(
                    color: ink.withValues(alpha: 0.8),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StaffSectionTitle(
            title: l.staffQuickActions,
            icon: Icons.bolt_rounded,
          ),
          StaffActionGrid(
            children: [
              StaffActionTile(
                icon: Icons.verified_user_rounded,
                label: l.adminApprovals,
                badge: pendingCount,
                onTap: () => tab.value = 1,
              ),
              StaffActionTile(
                icon: Icons.people_alt_rounded,
                label: l.navUsers,
                onTap: () => tab.value = 2,
              ),
              StaffActionTile(
                icon: Icons.storefront_rounded,
                label: l.adminMonitor,
                tone: p.harvestContainer,
                onTap: () => tab.value = 3,
              ),
              StaffActionTile(
                icon: Icons.tune_rounded,
                label: l.adminSystem,
                onTap: () => tab.value = 4,
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          overview.when(
            loading: () => const LoadingState(rows: 3),
            error: (error, _) => ErrorState(
              body: staffErrorText(error, l),
              onRetry: () => ref.invalidate(adminOverviewProvider),
            ),
            data: (data) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StaffKpiRow(
                  left: StaffKpi(
                    value: f.taka(data.gmv30),
                    label: l.adminGmv,
                    icon: Icons.stacked_line_chart_rounded,
                    trend: l.adminLast30Days,
                  ),
                  right: StaffKpi(
                    value: f.taka(data.commission30),
                    label: l.adminCommissionEarned,
                    icon: Icons.account_balance_rounded,
                    tone: p.harvestContainer,
                  ),
                ),
                const SizedBox(height: Space.xs),
                StaffKpiRow(
                  left: StaffKpi(
                    value: f.number(data.activeUsers),
                    label: l.adminActiveUsers,
                    icon: Icons.groups_rounded,
                  ),
                  right: StaffKpi(
                    value: f.number(data.newUsers7),
                    label: l.adminNewUsers,
                    icon: Icons.person_add_alt_1_rounded,
                    tone: p.harvestContainer,
                  ),
                ),
                const SizedBox(height: Space.lg),
                AdminSnapshot(overview: data),
                const SizedBox(height: Space.lg),
                SectionHeader(
                  title: l.adminApprovalQueue,
                  icon: Icons.fact_check_rounded,
                  actionLabel: l.actionSeeAll,
                  onAction: () => tab.value = 1,
                ),
                const SizedBox(height: Space.xs),
                if (approvalsFailed)
                  ErrorState(
                    body: staffErrorText(vendors.error ?? users.error!, l),
                    onRetry: () {
                      ref.invalidate(adminVendorsProvider);
                      ref.invalidate(adminUsersProvider);
                      ref.invalidate(adminOverviewProvider);
                    },
                  )
                else if (pendingCount == 0)
                  AppCard(
                    child: Text(
                      l.adminNoApprovals,
                      style: context.texts.bodyMedium,
                    ),
                  )
                else
                  AppCard(
                    child: Column(
                      children: [
                        for (final vendor in
                            (vendors.value ?? const <AdminVendor>[]).take(2))
                          ListRow(
                            leading: StaffAvatar(
                              icon: Icons.storefront_rounded,
                              size: 36,
                            ),
                            title: vendor.shopName,
                            subtitle: '${vendor.ownerName} · '
                                '${l.adminVendorApplication}',
                            trailing: OpsPill(
                              label: l.accountStatusPending,
                              tone: OpsTone.warning,
                            ),
                          ),
                        for (final account in
                            (users.value ?? const <PlatformUser>[]).take(2))
                          ListRow(
                            leading: StaffAvatar(
                              icon: Icons.person_rounded,
                              size: 36,
                            ),
                            title: account.name,
                            subtitle:
                                '${account.role.label(l)} · '
                                '${l.adminAccountApplication}',
                            trailing: OpsPill(
                              label: l.accountStatusPending,
                              tone: OpsTone.warning,
                            ),
                          ),
                        StaffLinkRow(
                          icon: Icons.arrow_forward_rounded,
                          label: l.adminOpenApprovals,
                          onTap: () => tab.value = 1,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          SectionHeader(
            title: l.adminRecentActivity,
            icon: Icons.history_rounded,
            actionLabel: l.actionSeeAll,
            onAction: () => tab.value = 4,
          ),
          const SizedBox(height: Space.xs),
          logs.when(
            loading: () => const LoadingState(rows: 1, showHeader: false),
            error: (error, _) => ErrorState(
              body: staffErrorText(error, l),
              onRetry: () => ref.invalidate(adminLogsProvider),
            ),
            data: (items) => AppCard(
              child: Column(
                children: [
                  for (final entry in items.take(3))
                    ListRow(
                      leading: Icon(
                        _logIcon(entry.type),
                        size: 20,
                        color: p.onSurfaceMuted,
                      ),
                      title: entry.message,
                      subtitle:
                          '${l.opsLogType(entry.type)} · '
                          '${f.relative(entry.at)}',
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _logIcon(OpsLogType type) => switch (type) {
        OpsLogType.collection => Icons.cloud_download_rounded,
        OpsLogType.voice => Icons.mic_rounded,
        OpsLogType.aiFallback => Icons.smart_toy_rounded,
        OpsLogType.audit => Icons.admin_panel_settings_rounded,
        OpsLogType.system => Icons.memory_rounded,
      };
}


class AdminApprovalsScreen extends ConsumerStatefulWidget {
  const AdminApprovalsScreen({super.key});

  @override
  ConsumerState<AdminApprovalsScreen> createState() =>
      _AdminApprovalsScreenState();
}

class _AdminApprovalsScreenState extends ConsumerState<AdminApprovalsScreen> {
  int _filter = 0;
  String? _busyId;
  ValueNotifier<int>? _tabs;


  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabs = ref.read(adminTabProvider);
    if (!identical(tabs, _tabs)) {
      _tabs?.removeListener(_onTabChanged);
      _tabs = tabs..addListener(_onTabChanged);
    }
  }

  void _onTabChanged() {
    if (_tabs?.value == 1) _reloadQueue();
  }

  void _reloadQueue() {
    ref.invalidate(adminVendorsProvider);
    ref.invalidate(adminUsersProvider);
    ref.invalidate(adminOverviewProvider);
  }

  @override
  void dispose() {
    _tabs?.removeListener(_onTabChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;
    final vendors = ref.watch(adminVendorsProvider('pending'));
    final users = ref.watch(adminUsersProvider(
      (query: '', role: null, status: AccountStatus.pending),
    ));
    final failure = vendors.error ?? users.error;

    final pendingVendors = _filter == 0 || _filter == 1
        ? vendors.value ?? const <AdminVendor>[]
        : const <AdminVendor>[];
    final pendingUsers = users.value
            ?.where((u) => _filter != 0 || u.role != Role.vendor)
            .where((u) => _filter == 0 || u.role.wire == _filterRole)
            .toList(growable: false) ??
        const <PlatformUser>[];

    final loading = vendors.isLoading || users.isLoading;
    final total = pendingVendors.length + pendingUsers.length;

    return AppScreen(
      title: l.adminApprovals,
      showBack: false,
      header: StaffTabHeader(
        title: l.adminApprovals,
        subtitle: l.adminApprovalBody,
        icon: Icons.verified_user_rounded,
        actions: [
          IconButton(
            tooltip: l.actionRetry,
            onPressed: () {
              ref.invalidate(adminVendorsProvider);
              ref.invalidate(adminUsersProvider);
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StaffNotice(
            icon: Icons.timer_rounded,
            title: l.adminSlaTitle,
            body: l.adminSlaBody,
            tone: p.harvestContainer,
          ),
          const SizedBox(height: Space.md),
          OpsFilters(
            labels: [
              l.filterAll,
              l.adminVendorsTab,
              l.roleExpert,
              l.roleFarmer,
            ],
            index: _filter,
            onChanged: (i) => setState(() => _filter = i),
          ),
          const SizedBox(height: Space.md),
          if (failure != null)
            ErrorState(
              body: staffErrorText(failure, l),
              onRetry: _reloadQueue,
            )
          else if (loading)
            const LoadingState(rows: 4)
          else if (total == 0)
            EmptyState(
              icon: Icons.task_alt_rounded,
              title: l.adminNoApprovals,
              body: l.adminNoApprovalsBody,
            )
          else ...[
            if (pendingVendors.isNotEmpty) ...[
              StaffSectionTitle(
                title: l.adminVendorApplications,
                icon: Icons.storefront_rounded,
                count: pendingVendors.length,
              ),
              for (final vendor in pendingVendors)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.xs),
                  child: _ApprovalCard(
                    icon: Icons.storefront_rounded,
                    title: vendor.shopName,
                    lines: [
                      '${vendor.ownerName} · ${vendor.ownerMobile}',
                      '${vendor.district} · ${l.adminLicense}: '
                          '${vendor.licenseNo}',
                      l.adminSubmitted(f.shortDate(vendor.submittedAt)),
                    ],
                    busy: _busyId == 'v-${vendor.id}',
                    disabled: _busyId != null,
                    onApprove: () => _approveVendor(vendor),
                    onReject: () => _rejectVendor(vendor),
                  ),
                ),
              const SizedBox(height: Space.sm),
            ],
            if (pendingUsers.isNotEmpty) ...[
              StaffSectionTitle(
                title: l.adminAccountApplications,
                icon: Icons.people_alt_rounded,
                count: pendingUsers.length,
              ),
              for (final account in pendingUsers)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.xs),
                  child: _ApprovalCard(
                    icon: account.role == Role.vendor
                        ? Icons.storefront_rounded
                        : account.role == Role.expert
                            ? Icons.school_rounded
                            : Icons.agriculture_rounded,
                    title: account.name,
                    badge: account.role.label(l),
                    lines: [
                      '${account.mobile} · ${account.district}',
                      l.adminSubmitted(f.shortDate(account.joinedAt)),
                    ],
                    busy: _busyId == 'u-${account.id}',
                    disabled: _busyId != null,
                    onApprove: () => _setUser(account, true),
                    onReject: () => _setUser(account, false),
                  ),
                ),
              const SizedBox(height: Space.sm),
            ],
            Text(
              l.adminPendingTotal(f.number(total)),
              textAlign: TextAlign.center,
              style: context.texts.labelSmall?.copyWith(color: p.onSurfaceMuted),
            ),
          ],
          const SizedBox(height: Space.sm),
          Text(
            l.adminApprovalFooter,
            textAlign: TextAlign.center,
            style: context.texts.labelSmall?.copyWith(color: p.onSurfaceMuted),
          ),
        ],
      ),
    );
  }

  String? get _filterRole => switch (_filter) {
        1 => Role.vendor.wire,
        2 => Role.expert.wire,
        3 => Role.farmer.wire,
        _ => null,
      };

  Future<void> _approveVendor(AdminVendor vendor) async {
    final l = AppL10n.of(context);
    setState(() => _busyId = 'v-${vendor.id}');
    try {
      await ref.read(adminRepositoryProvider).verifyVendor(vendor.id);
      _refresh();
      if (!mounted) return;
      setState(() => _busyId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.adminApprovedNow)),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(staffErrorText(error, l))),
      );
    }
  }

  Future<void> _rejectVendor(AdminVendor vendor) async {
    final l = AppL10n.of(context);
    final reason = await askStaffReason(
      context,
      title: l.adminRejectTitle,
      hint: l.adminReasonHint,
      actionLabel: l.adminReject,
    );
    if (reason == null || !mounted) return;
    setState(() => _busyId = 'v-${vendor.id}');
    try {
      await ref
          .read(adminRepositoryProvider)
          .rejectVendor(vendor.id, reason: reason);
      _refresh();
      if (!mounted) return;
      setState(() => _busyId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.adminRejectedNow)),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(staffErrorText(error, l))),
      );
    }
  }

  Future<void> _setUser(PlatformUser account, bool approve) async {
    final l = AppL10n.of(context);
    String? reason;
    if (!approve) {
      reason = await askStaffReason(
        context,
        title: l.adminRejectTitle,
        hint: l.adminReasonHint,
        actionLabel: l.adminReject,
      );
      if (reason == null || !mounted) return;
    }
    setState(() => _busyId = 'u-${account.id}');
    try {
      await ref.read(adminRepositoryProvider).setUserStatus(
            account.id,
            approve ? AccountStatus.active : AccountStatus.removed,
            reason: reason,
          );
      _refresh();
      if (!mounted) return;
      setState(() => _busyId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approve ? l.adminApprovedNow : l.adminRejectedNow,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(staffErrorText(error, l))),
      );
    }
  }

  void _refresh() {
    ref.invalidate(adminVendorsProvider);
    ref.invalidate(adminUsersProvider);
    ref.invalidate(adminOverviewProvider);
    ref.invalidate(adminLogsProvider);
  }
}

class _ApprovalCard extends StatelessWidget {
  const _ApprovalCard({
    required this.icon,
    required this.title,
    required this.lines,
    required this.busy,
    required this.disabled,
    required this.onApprove,
    required this.onReject,
    this.badge,
  });

  final IconData icon;
  final String title;
  final List<String> lines;
  final bool busy;
  final bool disabled;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final p = context.palette;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StaffAvatar(icon: icon),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.texts.titleSmall),
                    for (final line in lines)
                      Text(
                        line,
                        style: context.texts.bodySmall
                            ?.copyWith(color: p.onSurfaceMuted),
                      ),
                  ],
                ),
              ),
              if (badge != null)
                OpsPill(label: badge!, tone: OpsTone.primary),
            ],
          ),
          const SizedBox(height: Space.xs),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: l.adminApprove,
                  icon: Icons.check_rounded,
                  isLoading: busy,
                  isEnabled: !disabled,
                  onPressed: onApprove,
                ),
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: AppButton(
                  label: l.adminReject,
                  tone: AppButtonTone.danger,
                  isEnabled: !disabled,
                  onPressed: onReject,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}


class AdminMonitorScreen extends ConsumerStatefulWidget {
  const AdminMonitorScreen({super.key});

  @override
  ConsumerState<AdminMonitorScreen> createState() => _AdminMonitorScreenState();
}

class _AdminMonitorScreenState extends ConsumerState<AdminMonitorScreen> {
  int _mode = 0;
  int _orderFilter = 0;
  ValueNotifier<int>? _tabs;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabs = ref.read(adminTabProvider);
    if (!identical(tabs, _tabs)) {
      _tabs?.removeListener(_onTabChanged);
      _tabs = tabs..addListener(_onTabChanged);
    }
  }

  /// The shell keeps every tab alive, so the monitor did not rebuild when an
  /// admin came back to it and read a status from before the vendor's update.
  void _onTabChanged() {
    if (_tabs?.value == 3) {
      ref.invalidate(adminOrdersProvider);
      ref.invalidate(adminProductsProvider);
      ref.invalidate(adminAuctionProvider);
    }
  }

  @override
  void dispose() {
    _tabs?.removeListener(_onTabChanged);
    super.dispose();
  }

  static const List<OrderStatus?> _orderStatus = [
    null,
    OrderStatus.pending,
    OrderStatus.confirmed,
    OrderStatus.shipped,
    OrderStatus.delivered,
  ];

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final p = context.palette;
    final products = ref.watch(adminProductsProvider);
    final orders = ref.watch(adminOrdersProvider);

    return AppScreen(
      title: l.adminMonitor,
      showBack: false,
      onRefresh: () async {
        ref.invalidate(adminOrdersProvider);
        ref.invalidate(adminProductsProvider);
        ref.invalidate(adminAuctionProvider);
        // Await the request behind the mode that is actually on screen: awaiting
        // orders in Catalog mode stops the indicator while the catalog is still
        // loading, and the reverse ordering keeps it spinning after the visible
        // list has arrived.
        try {
          await switch (_mode) {
            0 => ref.read(adminOrdersProvider.future),
            1 => ref.read(adminProductsProvider.future),
            _ => ref.read(adminAuctionProvider.future),
          };
        } catch (_) {
          // Rendered below; this only ends the indicator.
        }
      },
      header: StaffTabHeader(
        title: l.adminMonitor,
        subtitle: l.adminMonitorSubtitle,
        icon: Icons.storefront_rounded,
        actions: [
          IconButton(
            tooltip: l.actionRetry,
            onPressed: () {
              ref.invalidate(adminProductsProvider);
              ref.invalidate(adminOrdersProvider);
              ref.invalidate(adminAuctionProvider);
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OpsFilters(
            labels: [l.adminOrders, l.adminCatalog, l.adminAuctionTitle],
            index: _mode,
            onChanged: (i) => setState(() => _mode = i),
          ),
          const SizedBox(height: Space.md),
          if (_mode == 0) ...[
            StaffNotice(
              icon: Icons.visibility_rounded,
              title: l.adminReadOnly,
              body: l.adminReadOnlyBody,
              tone: p.surfaceSunken,
            ),
            const SizedBox(height: Space.sm),
            OpsFilters(
              labels: [
                l.filterAll,
                l.orderStatusPending,
                l.orderStatusConfirmed,
                l.orderStatusShipped,
                l.orderStatusDelivered,
              ],
              index: _orderFilter,
              onChanged: (i) => setState(() => _orderFilter = i),
            ),
            const SizedBox(height: Space.sm),
            orders.when(
              loading: () => const LoadingState(rows: 4),
              error: (error, _) => ErrorState(
                body: staffErrorText(error, l),
                onRetry: () => ref.invalidate(adminOrdersProvider),
              ),
              data: (items) {
                final wanted = _orderStatus[_orderFilter];
                final shown = wanted == null
                    ? items
                    : items
                        .where((o) => o.status == wanted)
                        .toList(growable: false);
                if (shown.isEmpty) {
                  return EmptyState(
                    icon: Icons.receipt_long_rounded,
                    title: l.vendorNoOrders,
                    body: l.vendorNoOrdersBody,
                  );
                }
                return Column(
                  children: [
                    for (final order in shown)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Space.xs),
                        child: _AdminOrderCard(order: order),
                      ),
                  ],
                );
              },
            ),
          ] else if (_mode == 1) ...[
            StaffNotice(
              icon: Icons.inventory_2_rounded,
              title: l.adminCatalogNote,
              body: l.adminCatalogNoteBody,
            ),
            const SizedBox(height: Space.sm),
            products.when(
              loading: () => const LoadingState(rows: 4),
              error: (error, _) => ErrorState(
                body: staffErrorText(error, l),
                onRetry: () => ref.invalidate(adminProductsProvider),
              ),
              data: (items) => Column(
                children: [
                  for (final product in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.xs),
                      child: _AdminProductCard(
                        product: product,
                      ),
                    ),
                ],
              ),
            ),
          ] else
            const _AdminAuctionPanel(),
        ],
      ),
    );
  }
}

/// The auction, read-only.
///
/// The farmer-to-vendor auction is a marketplace the platform runs, so its
/// numbers belong on the monitor beside orders and the catalogue. The admin can
/// watch the block; there is no bid button here on purpose, and no way for the
/// admin role to settle a lot by hand — the server settles on expiry.
class _AdminAuctionPanel extends ConsumerWidget {
  const _AdminAuctionPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;
    final auction = ref.watch(adminAuctionProvider);

    return auction.when(
      loading: () => const LoadingState(rows: 3),
      error: (error, _) => ErrorState(
        body: staffErrorText(error, l),
        onRetry: () => ref.invalidate(adminAuctionProvider),
      ),
      data: (data) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StaffKpiRow(
            left: StaffKpi(
              value: f.number(data.liveLots),
              label: l.adminAuctionLive,
              icon: Icons.gavel_rounded,
            ),
            right: StaffKpi(
              value: f.number(data.soldToday),
              label: l.adminAuctionSoldToday,
              icon: Icons.task_alt_rounded,
              tone: p.harvestContainer,
            ),
          ),
          const SizedBox(height: Space.xs),
          StaffKpiRow(
            left: StaffKpi(
              value: f.taka(data.totalValue),
              label: l.adminAuctionValue,
              icon: Icons.stacked_line_chart_rounded,
            ),
            right: StaffKpi(
              value: f.number(data.awaitingBids.length),
              label: l.adminAuctionWaiting,
              icon: Icons.hourglass_empty_rounded,
              tone: p.harvestContainer,
            ),
          ),
          const SizedBox(height: Space.lg),
          StaffSectionTitle(
            title: l.adminAuctionRecent,
            icon: Icons.receipt_long_rounded,
          ),
          const SizedBox(height: Space.xs),
          if (data.recentSales.isEmpty)
            AppCard(child: Text(l.adminAuctionNoSales, style: context.texts.bodyMedium))
          else
            AppCard(
              child: Column(
                children: [
                  for (final sale in data.recentSales.take(6))
                    ListRow(
                      leading: StaffAvatar(
                        icon: Icons.gavel_rounded,
                        size: 36,
                      ),
                      title: sale.title,
                      subtitle: '${sale.farmerName} → ${sale.buyerName} · '
                          '${f.relative(sale.at)}',
                      trailing: Text(
                        f.taka(sale.total),
                        style: context.texts.labelLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: Space.lg),
          StaffSectionTitle(
            title: l.adminAuctionWaiting,
            icon: Icons.hourglass_empty_rounded,
          ),
          const SizedBox(height: Space.xs),
          if (data.awaitingBids.isEmpty)
            AppCard(
              child: Text(l.adminNoApprovals, style: context.texts.bodyMedium),
            )
          else
            AppCard(
              child: Column(
                children: [
                  for (final lot in data.awaitingBids)
                    ListRow(
                      leading: StaffAvatar(
                        icon: Icons.inventory_2_rounded,
                        size: 36,
                      ),
                      title: lot.title,
                      subtitle: '${lot.farmerName} · ${lot.district} · '
                          '${l.produceExpires} ${f.dateTime(lot.expiresAt)}',
                      trailing: Text(
                        f.taka(lot.askingPricePerMaund),
                        style: context.texts.labelLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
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

class _AdminOrderCard extends StatelessWidget {
  const _AdminOrderCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StaffAvatar(icon: Icons.receipt_long_rounded, size: 36),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(order.orderNo, style: context.texts.titleSmall),
                    Text(
                      '${order.vendor.shopName} · '
                      '${f.dateTime(order.createdAt)}',
                      maxLines: 2,
                      style: context.texts.bodySmall
                          ?.copyWith(color: p.onSurfaceMuted),
                    ),
                  ],
                ),
              ),
              OpsPill(
                label: order.status.label(l),
                tone: switch (order.status) {
                  OrderStatus.delivered => OpsTone.success,
                  OrderStatus.rejected || OrderStatus.cancelled => OpsTone.danger,
                  OrderStatus.pending => OpsTone.warning,
                  _ => OpsTone.primary,
                },
              ),
            ],
          ),
          const Divider(),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${l.adminItems}: ${f.number(order.items.length)}',
                  style: context.texts.bodySmall,
                ),
              ),
              Text(
                f.taka(order.totalAmount),
                style: context.texts.titleSmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AdminProductCard extends StatelessWidget {
  const _AdminProductCard({required this.product});

  final AdminProduct product;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StaffAvatar(icon: Icons.inventory_2_rounded, size: 38),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.titleSmall,
                    ),
                    Text(
                      '${product.shopName} · '
                      '${l.productCategory(product.category)}',
                      maxLines: 2,
                      style: context.texts.bodySmall
                          ?.copyWith(color: p.onSurfaceMuted),
                    ),
                  ],
                ),
              ),
              if (product.hidden)
                OpsPill(label: l.adminHidden, tone: OpsTone.danger),
            ],
          ),
          const SizedBox(height: Space.xs),
          Row(
            children: [
              Text(
                f.taka(product.price),
                style: context.texts.titleSmall,
              ),
              const SizedBox(width: Space.xs),
              Text(
                l.vendorStockLeft(f.number(product.stock)),
                style: context.texts.bodySmall
                    ?.copyWith(color: p.onSurfaceMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}


class AdminSystemScreen extends ConsumerWidget {
  const AdminSystemScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);
    final p = context.palette;
    final user = ref.watch(currentUserProvider);

    return AppScreen(
      title: l.adminSystem,
      showBack: false,
      header: StaffTabHeader(
        title: l.adminSystem,
        subtitle: l.adminSystemSubtitle,
        icon: Icons.tune_rounded,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StaffSectionTitle(
            title: l.adminOperations,
            icon: Icons.cable_rounded,
          ),
          AppCard(
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.history_rounded, color: p.primary),
                  title: Text(l.navLogs),
                  subtitle: Text(l.adminLogsSubtitle),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AdminLogsScreen(),
                    ),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.verified_user_rounded, color: p.primary),
                  title: Text(l.adminVendorApprovals),
                  subtitle: Text(l.adminVendorApprovalsSubtitle),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AdminVendorsScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          if (user != null)
            AppCard(
              child: Row(
                children: [
                  StaffAvatar(initials: user.initials, size: 48),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(user.name, style: context.texts.titleSmall),
                        Text(
                          '${user.role.label(l)} · ${user.mobile}',
                          style: context.texts.bodySmall
                              ?.copyWith(color: p.onSurfaceMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l.profileTitle,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const StaffProfileScreen(
                          showBack: true,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ],
              ),
            ),
          const SizedBox(height: Space.lg),
          Text(
            l.profileVersion('1.0.0'),
            textAlign: TextAlign.center,
            style: context.texts.labelSmall?.copyWith(color: p.onSurfaceMuted),
          ),
        ],
      ),
    );
  }
}

