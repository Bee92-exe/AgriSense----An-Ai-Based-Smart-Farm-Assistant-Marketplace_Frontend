import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/news_item.dart';

/// Who published an item, with a way back to the original when the source
/// recorded a link.
///
/// Scraped stories are credited to their publisher and must link back, so a real
/// http(s) URL renders as a link and anything else stays plain text — never a
/// label that looks tappable and does nothing.
class SourceCredit extends StatelessWidget {
  const SourceCredit({super.key, required this.source, this.style});

  final NewsSource source;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final uri = _linkFor(source.url);
    if (uri == null) {
      return Text(source.name, style: style);
    }

    return Semantics(
      link: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => unawaited(_open(uri)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(
            source.name,
            style: style?.copyWith(
              decoration: TextDecoration.underline,
              decorationColor: style?.color,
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
