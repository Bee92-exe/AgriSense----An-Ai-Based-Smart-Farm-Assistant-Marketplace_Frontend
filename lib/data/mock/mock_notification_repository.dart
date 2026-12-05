import '../models/app_notification.dart';
import '../repositories/notification_repository.dart';

/// An empty bell.
///
/// The widget tests run against demo data with no order or call history, so
/// there is nothing honest to invent here: the bell renders its empty state
/// exactly as a brand-new account sees it.
class MockNotificationRepository implements NotificationRepository {
  @override
  Future<NotificationFeed> list() async => const NotificationFeed.empty();

  @override
  Future<void> markRead(String id) async {}

  @override
  Future<void> markAllRead() async {}
}
