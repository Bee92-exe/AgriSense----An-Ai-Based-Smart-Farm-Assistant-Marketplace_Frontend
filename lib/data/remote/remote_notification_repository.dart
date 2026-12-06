import '../models/app_notification.dart';
import '../repositories/notification_repository.dart';
import 'api_client.dart';

class RemoteNotificationRepository implements NotificationRepository {
  RemoteNotificationRepository(this._api);

  final ApiClient _api;

  @override
  Future<NotificationFeed> list() async {
    final data = await _api.get('/notifications');
    final items = ((data['notifications'] as List<dynamic>?) ?? const [])
        .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
        .toList();
    return NotificationFeed(
      unread: (data['unread'] as num?)?.toInt() ?? 0,
      items: items,
    );
  }

  @override
  Future<void> markRead(String id) async {
    await _api.post('/notifications/$id/read');
  }

  @override
  Future<void> markAllRead() async {
    await _api.post('/notifications/read-all');
  }
}
