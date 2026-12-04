import 'package:flutter/material.dart';

import '../../core/widgets/app_screen.dart';
import '../../l10n/app_localizations.dart';
import 'farmer_snapshot.dart';

/// "আপনার খেত এক নজরে" as a page of its own.
///
/// It started life inside Home, which made the daily screen longer than the
/// thing a farmer opens it for — check the crop, read the alert, leave. The
/// numbers are still one tap away, from the profile menu.
class FarmSnapshotScreen extends StatelessWidget {
  const FarmSnapshotScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);

    return AppScreen(
      title: l.dashSnapshotTitle,
      child: FarmerSnapshot(),
    );
  }
}
