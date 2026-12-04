import 'package:flutter/material.dart';

import '../../data/models/user.dart';
import '../theme/app_metrics.dart';
import '../theme/app_theme.dart';

/// The account's photo, or its initials until a photo is uploaded.
///
/// One widget for the home header, the profile card and the editor: the three
/// used to build their own circles, so the ring, the fallback and the tap
/// target could disagree about the same account.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.user,
    this.size = Sizes.avatar,
    this.background,
    this.foreground,
    this.onTap,
    this.showAddBadge = false,
  });

  final AppUser user;
  final double size;

  /// Overrides for the home hero, whose band inverts the page's own colours.
  final Color? background;
  final Color? foreground;

  final VoidCallback? onTap;

  /// A small camera dot, shown where the avatar is the way to change the photo.
  final bool showAddBadge;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bg = background ?? p.primaryContainer;
    final fg = foreground ?? p.onPrimaryContainer;

    Widget initials() => Center(
          child: Text(
            user.initials,
            style: context.texts.titleSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
              fontSize: size * 0.34,
            ),
          ),
        );

    final url = user.avatarUrl;
    final photo = url == null
        ? initials()
        : Image.network(
            url,
            width: size,
            height: size,
            fit: BoxFit.cover,
            // A broken or unreachable image falls back to the initials rather
            // than an empty circle; a farmer on a thin connection still has to
            // recognise their own account.
            errorBuilder: (_, _, _) => initials(),
          );

    Widget avatar = Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
        border: Border.all(
          color: fg.withValues(alpha: 0.28),
          width: p.borderWidth,
        ),
      ),
      child: photo,
    );

    if (showAddBadge) {
      avatar = Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: size * 0.34,
              height: size * 0.34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.harvest,
                border: Border.all(color: p.surface, width: p.borderWidth),
              ),
              child: Icon(
                Icons.photo_camera_rounded,
                size: size * 0.2,
                color: p.onHarvest,
              ),
            ),
          ),
        ],
      );
    }

    if (onTap == null) return avatar;

    return Semantics(
      button: true,
      label: user.name,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: avatar,
      ),
    );
  }
}
