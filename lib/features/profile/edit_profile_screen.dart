import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/providers/session_provider.dart';
import '../../core/theme/app_metrics.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ambience.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_screen.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/auth_repository.dart';
import '../../l10n/app_localizations.dart';

/// The profile editor, shared by every role.
///
/// Each role owns a different set of facts — a farmer's land, a vendor's shop
/// name, an expert's specialization — so the form shows only the fields that
/// role can actually change and leaves the rest out rather than presenting a
/// disabled field the account can never edit. The phone number is shown but not
/// editable: changing it is a re-verification flow, not a text field.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _name;
  late final TextEditingController _district;
  late final TextEditingController _farmSize;
  late final TextEditingController _shopName;
  late final TextEditingController _specialization;

  bool _saving = false;
  bool _uploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(currentUserProvider);
    _name = TextEditingController(text: user?.name ?? '');
    _district = TextEditingController(text: user?.district ?? '');
    _farmSize = TextEditingController(text: _land(user?.farmSize));
    _shopName = TextEditingController(text: user?.vendor?.shopName ?? '');
    _specialization =
        TextEditingController(text: user?.expert?.specialization ?? '');
  }

  /// 2.5 stays 2.5; 3.0 is shown as 3, because a farmer typed "3".
  static String _land(double? value) {
    if (value == null) return '';
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toString();
  }

  @override
  void dispose() {
    _name.dispose();
    _district.dispose();
    _farmSize.dispose();
    _shopName.dispose();
    _specialization.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final l = AppL10n.of(context);
    final messenger = ScaffoldMessenger.of(context);

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref.read(sessionProvider.notifier).saveProfile(
            name: _name.text.trim(),
            district: _district.text.trim(),
            // Sent as text so an emptied box can mean "clear it"; parsing here
            // would turn that into null, which the API reads as "no change".
            farmSize: user.role == Role.farmer ? _farmSize.text.trim() : null,
            businessName:
                user.role == Role.vendor ? _shopName.text.trim() : null,
            specialization:
                user.role == Role.expert ? _specialization.text.trim() : null,
          );
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l.profileSaved)));
      context.pop();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message(Localizations.localeOf(context).languageCode);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = l.profileSaveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Uploads as soon as a photo is chosen.
  ///
  /// Delaying it to the Save button would mean holding the bytes in memory and
  /// then having two things that can fail under one button; the photo is its own
  /// small transaction, and the header redraws when it lands.
  Future<void> _takePhoto(ImageSource source) async {
    final l = AppL10n.of(context);
    final messenger = ScaffoldMessenger.of(context);

    setState(() => _error = null);
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (file == null) return;

      final bytes = await file.readAsBytes();
      if (!mounted) return;

      setState(() => _uploading = true);
      await ref
          .read(sessionProvider.notifier)
          .saveAvatar(bytes: bytes, filename: file.name);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l.profileSaved)));
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message(Localizations.localeOf(context).languageCode);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = l.profilePhotoFailed);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _choosePhotoSource() async {
    final l = AppL10n.of(context);
    final p = context.palette;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.photo_camera_rounded, color: p.primary),
              title: Text(l.diagnosisOpenCamera),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: Icon(Icons.photo_library_rounded, color: p.primary),
              title: Text(l.diagnosisFromGallery),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );

    if (source == null) return;
    await _takePhoto(source);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context);
    final p = context.palette;
    final user = ref.watch(currentUserProvider);

    if (user == null) {
      return AppScreen(title: l.profileEditTitle, child: const SizedBox());
    }

    return AppScreen(
      title: l.profileEditTitle,
      ambience: AmbienceMood.profile,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(
              children: [
                Center(
                  child: UserAvatar(
                    user: user,
                    size: 96,
                    showAddBadge: true,
                    onTap: _uploading ? null : _choosePhotoSource,
                  ),
                ),
                const SizedBox(height: Space.sm),
                Text(
                  l.profilePhotoHint,
                  textAlign: TextAlign.center,
                  style: context.texts.bodySmall
                      ?.copyWith(color: p.onSurfaceMuted),
                ),
                const SizedBox(height: Space.xs),
                AppButton(
                  label: l.profilePhotoChange,
                  tone: AppButtonTone.quiet,
                  icon: Icons.photo_camera_rounded,
                  isLoading: _uploading,
                  onPressed: _uploading ? null : _choosePhotoSource,
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: l.profileName,
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                  ),
                  validator: (value) {
                    final text = (value ?? '').trim();
                    if (text.length < 2) return l.profileNameInvalid;
                    return null;
                  },
                ),
                // 16, not 12: an outlined field's floating label sits on its
                // top border, and at run spacing the next field's label touched
                // the border above it.
                const SizedBox(height: Space.md),
                TextFormField(
                  controller: _district,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: l.profileDistrict,
                    prefixIcon: const Icon(Icons.place_outlined),
                  ),
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? l.profileDistrictInvalid : null,
                ),
                if (user.role == Role.farmer) ...[
                  const SizedBox(height: Space.md),
                  TextFormField(
                    controller: _farmSize,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: InputDecoration(
                      labelText: l.profileFarmSize,
                      prefixIcon: const Icon(Icons.landscape_outlined),
                    ),
                  ),
                ],
                if (user.role == Role.vendor) ...[
                  const SizedBox(height: Space.md),
                  TextFormField(
                    controller: _shopName,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: l.profileShopName,
                      prefixIcon: const Icon(Icons.storefront_outlined),
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? l.profileShopNameInvalid
                        : null,
                  ),
                ],
                if (user.role == Role.expert) ...[
                  const SizedBox(height: Space.md),
                  TextFormField(
                    controller: _specialization,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: l.profileSpecialization,
                      prefixIcon: const Icon(Icons.workspace_premium_outlined),
                    ),
                  ),
                ],
                const SizedBox(height: Space.md),
                // Shown, not editable: the number is the account's identity and
                // changing it needs a fresh OTP, not a text field.
                AppCard(
                  tint: p.surfaceSunken,
                  child: Row(
                    children: [
                      Icon(Icons.phone_iphone_rounded, color: p.onSurfaceMuted),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.profileMobile,
                              style: context.texts.bodySmall
                                  ?.copyWith(color: p.onSurfaceMuted),
                            ),
                            Text(
                              user.mobile,
                              style: context.texts.titleSmall,
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.lock_outline_rounded, color: p.onSurfaceMuted),
                    ],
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
          const SizedBox(height: Space.lg),
          AppButton(
            label: l.actionSave,
            icon: Icons.check_rounded,
            isLoading: _saving,
            isEnabled: !_uploading,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
