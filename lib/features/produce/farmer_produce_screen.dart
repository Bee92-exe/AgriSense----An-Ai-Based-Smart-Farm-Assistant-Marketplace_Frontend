import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/providers/session_provider.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_screen.dart';
import '../../core/widgets/states.dart';
import '../../data/models/enums.dart';
import '../../data/models/produce.dart';
import '../../data/providers.dart';
import '../../data/repositories/auth_repository.dart';
import '../../l10n/app_localizations.dart';
import 'produce_ui.dart';

/// কৃষকের ফসল — the farmer as a seller.
///
/// A lot is listed in maunds at a price per maund, which is how the haat talks;
/// the server converts to kilograms. The screen also carries the auction clock so
/// a farmer can see whether a lot is actually biddable yet.
class FarmerProduceScreen extends ConsumerWidget {
  const FarmerProduceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppL10n.of(context);
    final feed = ref.watch(myLotsProvider);

    return AppScreen(
      title: l.produceMyCrops,
      // The page owns its scrolling: the lot list uses a ListView so pull-to-
      // refresh and the pinned bottom bar behave.
      scrollable: false,
      actions: [
        IconButton(
          tooltip: l.produceNewLot,
          onPressed: () => context.push(Routes.produceNew),
          icon: const Icon(Icons.add_rounded),
        ),
      ],
      child: feed.when(
        loading: () => const LoadingState(rows: 3),
        error: (_, _) =>
            ErrorState(onRetry: () => ref.invalidate(myLotsProvider)),
        data: (feed) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(myLotsProvider),
          child: ListView(
            padding: const EdgeInsets.only(bottom: Space.xl),
            children: [
              AuctionBanner(window: feed.window),
              const SizedBox(height: Space.md),
              if (feed.lots.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.xl),
                  child: EmptyState(
                    icon: Icons.agriculture_outlined,
                    title: l.produceEmptyMyLots,
                    body: l.produceEmptyMyLotsBody,
                    actionLabel: l.produceNewLot,
                    onAction: () => context.push(Routes.produceNew),
                  ),
                )
              else
                for (final lot in feed.lots)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.sm),
                    child: _MyLotCard(lot: lot),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MyLotCard extends ConsumerStatefulWidget {
  const _MyLotCard({required this.lot});

  final CropLot lot;

  @override
  ConsumerState<_MyLotCard> createState() => _MyLotCardState();
}

class _MyLotCardState extends ConsumerState<_MyLotCard> {
  bool _working = false;

  Future<void> _withdraw() async {
    final l = AppL10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() => _working = true);
    try {
      await ref.read(produceRepositoryProvider).withdrawLot(widget.lot.id);
      // The farmer may have left the screen while the request was in flight.
      // The root container outlives it, so the home summary still refreshes.
      container.invalidate(produceSummaryProvider);
      if (!mounted) return;
      ref.invalidate(myLotsProvider);
      messenger.showSnackBar(SnackBar(content: Text(l.produceWithdrawDone)));
    } on ApiException catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error.message(Localizations.localeOf(context).languageCode),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final f = AppFormat.of(context);
    final p = context.palette;
    final lot = widget.lot;
    final canWithdraw = lot.isLive && !lot.hasBid;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LotPhoto(url: lot.imageUrl, size: 72),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lot.title, style: context.texts.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      '${lot.district} • ${f.number(lot.quantityMaund, decimals: lot.quantityMaund % 1 == 0 ? 0 : 1)} ${l.produceMaundUnit}',
                      style: context.texts.bodySmall?.copyWith(
                        color: p.onSurfaceMuted,
                      ),
                    ),
                    const SizedBox(height: Space.xs),
                    LotStatusChip(status: lot.status),
                    const SizedBox(height: Space.xxs),
                    Text(
                      lot.hasBid
                          ? '${l.produceCurrentBid} ${f.taka(lot.currentBidPerMaund!)} / ${l.produceMaundUnit}'
                          : '${l.produceAsking} ${f.taka(lot.askingPricePerMaund)} / ${l.produceMaundUnit}',
                      style: context.texts.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: lot.hasBid ? p.success : p.onSurfaceMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (lot.isLive && lot.bidClosesAt != null) ...[
            const SizedBox(height: Space.xs),
            Text(
              '${l.produceClosesIn} ${timeLeftText(context, lot.bidClosesAt!)}',
              style: context.texts.labelSmall?.copyWith(color: p.error),
            ),
          ],
          if (lot.status == 'SOLD' && lot.buyerName != null) ...[
            const SizedBox(height: Space.xs),
            Text(
              '${l.produceBoughtBy}: ${lot.buyerName}'
              '${lot.buyerPhone == null ? '' : ' • ${lot.buyerPhone}'}',
              style: context.texts.bodySmall,
            ),
          ],
          if (canWithdraw) ...[
            const SizedBox(height: Space.sm),
            AppButton(
              label: l.produceWithdraw,
              onPressed: _working ? null : _withdraw,
              tone: AppButtonTone.secondary,
              expand: false,
              icon: Icons.undo_rounded,
            ),
          ],
        ],
      ),
    );
  }
}

/// The listing form. One photo, like a Daraz listing, taken or picked here and
/// uploaded right after the lot is created.
class NewLotScreen extends ConsumerStatefulWidget {
  const NewLotScreen({super.key});

  @override
  ConsumerState<NewLotScreen> createState() => _NewLotScreenState();
}

class _NewLotScreenState extends ConsumerState<NewLotScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _maunds = TextEditingController();
  final _rate = TextEditingController();
  final _district = TextEditingController();
  final _description = TextEditingController();
  final _picker = ImagePicker();

  CropType _crop = CropType.rice;
  XFile? _photo;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(currentUserProvider);
    _district.text = user?.district ?? '';
  }

  @override
  void dispose() {
    _title.dispose();
    _maunds.dispose();
    _rate.dispose();
    _district.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 85,
    );
    if (file == null || !mounted) return;
    setState(() => _photo = file);
  }

  Future<void> _save() async {
    final l = AppL10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    if (!(_form.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final repository = ref.read(produceRepositoryProvider);
      final lot = await repository.listLot(
        crop: _crop,
        title: _title.text.trim(),
        quantityMaund: double.parse(_maunds.text.trim()),
        askingPricePerMaund: int.parse(_rate.text.trim()),
        district: _district.text.trim(),
        description: _description.text.trim(),
      );
      container.invalidate(produceSummaryProvider);

      if (_photo != null) {
        try {
          await repository.uploadPhoto(
            lotId: lot.id,
            bytes: await _photo!.readAsBytes(),
            filename: _photo!.name,
          );
        } catch (_) {
          // The lot exists either way; a missing photo must not lose the listing.
          messenger.showSnackBar(SnackBar(content: Text(l.producePhotoFailed)));
        }
      }

      if (!mounted) return;
      ref.invalidate(myLotsProvider);
      messenger.showSnackBar(SnackBar(content: Text(l.produceSaved)));
      context.pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message(Localizations.localeOf(context).languageCode);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = l.produceSaveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final p = context.palette;

    return AppScreen(
      title: l.produceNewLot,
      // The page owns its scrolling: the lot list uses a ListView so pull-to-
      // refresh and the pinned bottom bar behave.
      scrollable: false,
      bottomBar: AppButton(
        label: l.produceSaveLot,
        onPressed: _saving ? null : _save,
        isLoading: _saving,
        icon: Icons.gavel_rounded,
      ),
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.only(bottom: Space.xl),
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.producePhoto, style: context.texts.titleSmall),
                  const SizedBox(height: Space.sm),
                  Row(
                    children: [
                      LotPhoto(url: null, size: 88),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: AppButton(
                          label: _photo == null
                              ? l.produceAddPhoto
                              : l.produceChangePhoto,
                          onPressed: _saving ? null : _pickPhoto,
                          tone: AppButtonTone.secondary,
                          icon: Icons.add_a_photo_outlined,
                        ),
                      ),
                    ],
                  ),
                  if (_photo != null)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.xs),
                      child: Text(
                        _photo!.name,
                        style: context.texts.bodySmall?.copyWith(
                          color: p.onSurfaceMuted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.sm),
            AppCard(
              child: Column(
                children: [
                  DropdownButtonFormField<CropType>(
                    initialValue: _crop,
                    decoration: InputDecoration(labelText: l.produceCrop),
                    items: [
                      for (final crop in CropType.values)
                        DropdownMenuItem(
                          value: crop,
                          child: Text(_cropLabel(l, crop)),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _crop = value ?? _crop),
                  ),
                  const SizedBox(height: Space.sm),
                  TextFormField(
                    controller: _title,
                    enabled: !_saving,
                    maxLength: 160,
                    decoration: InputDecoration(
                      labelText: l.produceTitleLabel,
                      counterText: '',
                    ),
                    validator: (value) => (value ?? '').trim().length < 3
                        ? l.produceTitleLabel
                        : null,
                  ),
                  const SizedBox(height: Space.sm),
                  TextFormField(
                    controller: _maunds,
                    enabled: !_saving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: l.produceQuantityMaund,
                      suffixText: l.produceMaundUnit,
                    ),
                    validator: (value) {
                      final parsed = double.tryParse((value ?? '').trim());
                      return parsed == null || parsed <= 0
                          ? l.produceQuantityMaund
                          : null;
                    },
                  ),
                  const SizedBox(height: Space.sm),
                  TextFormField(
                    controller: _rate,
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: l.produceRatePerMaund,
                      suffixText: '৳/${l.produceMaundUnit}',
                    ),
                    validator: (value) {
                      final parsed = int.tryParse((value ?? '').trim());
                      return parsed == null || parsed < 50
                          ? l.produceRatePerMaund
                          : null;
                    },
                  ),
                  const SizedBox(height: Space.sm),
                  TextFormField(
                    controller: _district,
                    enabled: !_saving,
                    maxLength: 120,
                    decoration: InputDecoration(
                      labelText: l.produceDistrict,
                      counterText: '',
                    ),
                    validator: (value) => (value ?? '').trim().length < 2
                        ? l.produceDistrict
                        : null,
                  ),
                  const SizedBox(height: Space.sm),
                  TextFormField(
                    controller: _description,
                    enabled: !_saving,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 800,
                    decoration: InputDecoration(
                      labelText: l.produceDescription,
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: Space.sm),
              Text(
                _error!,
                style: context.texts.bodySmall?.copyWith(color: p.error),
              ),
            ],
            const SizedBox(height: Space.sm),
            Text(
              l.produceLotLifetime,
              style: context.texts.bodySmall?.copyWith(color: p.onSurfaceMuted),
            ),
          ],
        ),
      ),
    );
  }

  String _cropLabel(AppL10n l, CropType crop) => switch (crop) {
    CropType.rice => l.diagnosisCropRice,
    CropType.potato => l.diagnosisCropPotato,
    CropType.tomato => l.diagnosisCropTomato,
  };
}
