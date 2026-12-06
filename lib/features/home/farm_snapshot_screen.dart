import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/app_screen.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';
import 'farmer_snapshot.dart';

/// "আপনার খেত এক নজরে" as a page of its own.
///
/// It started life inside Home, which made the daily screen longer than the
/// thing a farmer opens it for — check the crop, read the alert, leave. The
/// numbers are still one tap away, from the profile menu.
class FarmSnapshotScreen extends ConsumerWidget {
  const FarmSnapshotScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);

    return AppScreen(
      title: l.dashSnapshotTitle,
      // The earnings card reads the summary, and nothing on this page could
      // re-read it: a sale that landed after the page opened stayed invisible
      // until the farmer left and came back.
      onRefresh: () async {
        ref.invalidate(produceSummaryProvider);
        await ref.read(produceSummaryProvider.future);
      },
      child: const FarmerSnapshot(),
    );
  }
}
