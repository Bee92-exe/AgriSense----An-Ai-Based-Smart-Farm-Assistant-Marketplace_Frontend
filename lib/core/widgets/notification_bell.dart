import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/app_notification.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';
import '../providers/session_provider.dart';
import '../theme/app_metrics.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'states.dart';

/// The bell's feed.
///
/// Keyed on the account, because the rows name orders, answers and call
/// requests: retained across a sign-out, the next person on a shared handset
/// opened the bell to the previous farmer's notifications.
final notificationsProvider = FutureProvider.autoDispose<NotificationFeed>((ref) {
  final userId = ref.watch(currentUserProvider.select((user) => user?.id));
  if (userId == null) {
    return const NotificationFeed(items: [], unread: 0);
  }
  return ref.watch(notificationRepositoryProvider).list();
});

/// The bell in a role's header.
///
/// One widget for all three consoles: a farmer, a shop and an expert all need
/// the same thing — a count of what is new and somewhere to read it — and three
/// near-identical implementations would drift. The colours are passed in because
/// two of the three headers are painted panels rather than the page surface.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key, this.foreground, this.background});

  final Color? foreground;
  final Color? background;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);
    final p = context.palette;
    final ink = foreground ?? p.onSurface;
    // `isLoading` is true while the feed is being fetched for a *new* account
    // too, and Riverpod keeps the previous account's value in `value` until the
    // new one arrives. Reading that value showed A's unread count to B.
    final feed = ref.watch(notificationsProvider);
    final unread = feed.isLoading ? 0 : (feed.value?.unread ?? 0);

    return Semantics(
      button: true,
      label: unread > 0 ? '${l.notificationsTitle} ($unread)' : l.notificationsTitle,
      child: IconButton(
        tooltip: l.notificationsTitle,
        onPressed: () => showNotificationsSheet(context),
        icon: SizedBox(
          width: 40,
          height: 40,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: background ?? ink.withValues(alpha: 0.10),
                  border: Border.all(
                    color: ink.withValues(alpha: 0.35),
                    width: p.borderWidth,
                  ),
                ),
                child: Icon(
                  unread > 0
                      ? Icons.notifications_rounded
                      : Icons.notifications_none_rounded,
                  size: 20,
                  color: ink,
                ),
              ),
              // A dot rather than a badge widget: the count is read out in the
              // semantic label, and a number this small would be unreadable at
              // 1.3x text on a 320dp phone.
              if (unread > 0)
                Positioned(
                  top: 2,
                  right: 2,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: p.error,
                      shape: BoxShape.circle,
                      border: Border.all(color: p.surface, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showNotificationsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _NotificationsSheet(),
  );
}

class _NotificationsSheet extends ConsumerStatefulWidget {
  const _NotificationsSheet();

  @override
  ConsumerState<_NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends ConsumerState<_NotificationsSheet> {
  @override
  void initState() {
    super.initState();
    // The feed is autoDispose and the bell watches it too, so without this the
    // sheet could open on a list fetched when the header first built — empty,
    // and never showing anything that arrived since.
    //
    // Deferred by a frame: invalidating during `initState` rebuilds the header
    // that is still mounted above this sheet, which Flutter asserts on as a
    // provider change during build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(notificationsProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final p = context.palette;
    final feed = ref.watch(notificationsProvider);
    final unread = feed.value?.unread ?? 0;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: p.outline, width: p.borderWidth)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.xs),
              child: Row(
                children: [
                  Icon(Icons.notifications_rounded, color: p.primary),
                  const SizedBox(width: Space.xs),
                  Expanded(
                    child: Text(l.notificationsTitle, style: context.texts.titleMedium),
                  ),
                  if (unread > 0)
                    TextButton(
                      onPressed: () async {
                        try {
                          await ref.read(notificationRepositoryProvider).markAllRead();
                        } finally {
                          ref.invalidate(notificationsProvider);
                        }
                      },
                      child: Text(l.notificationMarkAllRead),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: feed.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(Space.md),
                  child: LoadingState(rows: 3, showHeader: false),
                ),
                error: (_, _) => Padding(
                  padding: const EdgeInsets.all(Space.md),
                  child: ErrorState(
                    onRetry: () => ref.invalidate(notificationsProvider),
                  ),
                ),
                data: (data) {
                  if (data.items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(Space.md),
                      child: EmptyState(
                        icon: Icons.notifications_none_rounded,
                        title: l.notificationsEmpty,
                        body: l.notificationsEmptyBody,
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: Space.xs),
                    itemCount: data.items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) => _NotificationRow(
                      notification: data.items[index],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: Space.xs),
          ],
        ),
      ),
    );
  }
}

class _NotificationRow extends ConsumerWidget {
  const _NotificationRow({required this.notification});

  final AppNotification notification;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final n = notification;

    final icon = switch (n.kind) {
      'call_request' => Icons.call_rounded,
      'order' => Icons.receipt_long_rounded,
      'question' => Icons.forum_rounded,
      'diagnosis' => Icons.eco_rounded,
      // A lot sold, a lot expired, or a bid was overtaken.
      'auction' => Icons.gavel_rounded,
      _ => Icons.notifications_rounded,
    };

    return InkWell(
      onTap: () async {
        if (n.read) return;
        try {
          await ref.read(notificationRepositoryProvider).markRead(n.id);
        } finally {
          ref.invalidate(notificationsProvider);
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: Space.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.surfaceSunken,
                borderRadius: Radii.chipAll,
                border: Border.all(color: p.outline, width: p.borderWidth),
              ),
              child: Icon(icon, size: 18, color: p.primary),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.titleBn,
                    style: context.texts.titleSmall?.copyWith(
                      fontWeight: n.read ? FontWeight.w500 : FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    n.bodyBn,
                    style: context.texts.bodySmall?.copyWith(
                      color: p.onSurfaceMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    AppFormat.of(context).relative(n.createdAt),
                    style: context.texts.labelSmall?.copyWith(
                      color: p.onSurfaceMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (!n.read)
              Padding(
                padding: const EdgeInsets.only(left: Space.xs, top: 4),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
