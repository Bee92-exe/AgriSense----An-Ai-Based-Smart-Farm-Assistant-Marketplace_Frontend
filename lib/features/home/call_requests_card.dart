import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../data/models/ops.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';
import '../staff/staff_widgets.dart';

/// Requests from an expert or a shop that want to be called.
final incomingCallsProvider =
    FutureProvider.autoDispose<List<CallRequest>>((ref) async {
  final (incoming, _) = await ref.watch(callRepositoryProvider).mine();
  return incoming;
});

/// The farmer's side of the callback queue.
///
/// The app cannot ring a phone, so "call me" arrives here as a request. It is on
/// Home rather than behind a tab because it is only useful if it is seen.
class CallRequestsCard extends ConsumerWidget {
  const CallRequestsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calls = ref.watch(incomingCallsProvider);
    final requests = calls.value ?? const <CallRequest>[];
    if (requests.isEmpty) return const SizedBox.shrink();

    final l = AppL10n.of(context);
    final p = context.palette;

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.call_rounded, size: 18, color: p.harvest),
                const SizedBox(width: 6),
                Text(
                  l.callRequestsTitle,
                  style: context.texts.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: Space.xs),
            for (final request in requests.take(3))
              // Keyed by the request, not by position: when one is completed the
              // list shrinks and Flutter would otherwise reuse the finished row's
              // state — including its spinner — for the request that moved up.
              _CallRequestRow(key: ValueKey(request.id), request: request),
          ],
        ),
      ),
    );
  }
}

class _CallRequestRow extends ConsumerStatefulWidget {
  const _CallRequestRow({super.key, required this.request});

  final CallRequest request;

  @override
  ConsumerState<_CallRequestRow> createState() => _CallRequestRowState();
}

class _CallRequestRowState extends ConsumerState<_CallRequestRow> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final p = context.palette;
    final request = widget.request;
    final who = request.requesterName.isEmpty ? '—' : request.requesterName;
    final channel = request.isCall ? l.staffCall : l.staffMessage;

    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  who,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.bodyMedium,
                ),
                Text(
                  request.note?.isNotEmpty == true
                      ? '$channel · ${request.note}'
                      : channel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.bodySmall
                      ?.copyWith(color: p.onSurfaceMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.xs),
          AppButton(
            label: l.staffCompleted,
            tone: AppButtonTone.quiet,
            expand: false,
            isLoading: _busy,
            onPressed: _complete,
          ),
        ],
      ),
    );
  }

  Future<void> _complete() async {
    final l = AppL10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(callRepositoryProvider).complete(widget.request.id);
      ref.invalidate(incomingCallsProvider);
      messenger.showSnackBar(SnackBar(content: Text(l.staffCompleted)));
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(
        SnackBar(content: Text(staffErrorText(error, l))),
      );
    } finally {
      // The row usually disappears with the refreshed list, but not always —
      // a failed refresh left it spinning forever.
      if (mounted && _busy) setState(() => _busy = false);
    }
  }
}
