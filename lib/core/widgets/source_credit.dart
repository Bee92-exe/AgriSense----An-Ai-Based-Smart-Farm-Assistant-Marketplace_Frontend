import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/link.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/news_item.dart';
import '../theme/app_metrics.dart';

/// Who published an item, with a way back to the original when the source
/// recorded a link.
///
/// Scraped stories are credited to their publisher and must link back, so a real
/// http(s) URL renders as a link and anything else stays plain text — never a
/// label that looks tappable and does nothing.
class SourceCredit extends StatelessWidget {
  const SourceCredit({
    super.key,
    required this.source,
    this.style,
    this.launcher,
  });

  final NewsSource source;
  final TextStyle? style;

  /// How the URL is opened. Production uses the platform browser; tests inject
  /// their own so a tap can be asserted without launching anything.
  final Future<void> Function(Uri uri)? launcher;

  @override
  Widget build(BuildContext context) {
    final uri = _linkFor(source.url);
    if (uri == null) {
      return Text(source.name, style: style);
    }

    final open = launcher ?? _open;

    // `Link` is what makes this a link on the web: it renders a real `<a href>`,
    // so a screen reader offers it while navigating by link and the browser
    // shows the destination. A bare `InkWell` with `Semantics(link: true)`
    // announces a link that has nowhere to go.
    return Link(
      uri: uri,
      target: LinkTarget.blank,
      builder: (context, followLink) => Semantics(
        link: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () {
            // An injected launcher wins: it is the seam tests use, and it must
            // not be shadowed by the delegate's own navigation.
            final custom = launcher;
            if (custom != null) {
              unawaited(custom(uri));
              return;
            }
            // On web the widget owns the navigation; on native the delegate
            // calls url_launcher itself.
            final follow = followLink;
            unawaited(follow != null ? follow() : open(uri));
          },
          child: ConstrainedBox(
            // A single line of bodySmall is well under the tap minimum, and a
            // miss here opens nothing at all — this is a credit line, not a
            // dense toolbar, so the height is worth the pixels.
            constraints: const BoxConstraints(minHeight: Sizes.minTapTarget),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                source.name,
                style: style?.copyWith(
                  decoration: TextDecoration.underline,
                  decorationColor: style?.color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Opens the publisher's page in the platform browser. A link that will not
  /// open is not worth an error dialog over the story the farmer is reading.
  Future<void> _open(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return;
    }
  }
}

Uri? _linkFor(String? url) {
  if (url == null || url.isEmpty) return null;
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  final isWeb = uri.scheme == 'http' || uri.scheme == 'https';
  return isWeb && uri.host.isNotEmpty ? uri : null;
}
