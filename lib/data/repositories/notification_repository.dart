import '../models/app_notification.dart';

/// The rows behind the bell in each role's header.
abstract interface class NotificationRepository {
  Future<NotificationFeed> list();

  Future<void> markRead(String id);

  Future<void> markAllRead();
}
