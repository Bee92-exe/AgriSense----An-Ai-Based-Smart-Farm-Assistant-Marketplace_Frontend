import 'package:flutter/foundation.dart';

/// One entry in the account's bell.
///
/// The server writes the Bangla line, because the event that caused it (an
/// order moving to shipped, an expert replying) is known there and not here.
@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.titleBn,
    required this.bodyBn,
    required this.read,
    required this.createdAt,
  });

  final String id;

  /// `call_request | order | question | diagnosis` — used for the icon only.
  final String kind;
  final String titleBn;
  final String bodyBn;
  final bool read;
  final DateTime createdAt;

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] as String,
        kind: json['kind'] as String? ?? 'order',
        titleBn: json['title_bn'] as String? ?? '',
        bodyBn: json['body_bn'] as String? ?? '',
        read: json['read'] as bool? ?? false,
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.now(),
      );
}

/// The list and the badge count travel together: a bell that shows a recent
/// page but counts its own length under-reports as soon as there are more than
/// forty unread rows.
@immutable
class NotificationFeed {
  const NotificationFeed({required this.unread, required this.items});

  const NotificationFeed.empty()
      : unread = 0,
        items = const <AppNotification>[];

  final int unread;
  final List<AppNotification> items;
}
