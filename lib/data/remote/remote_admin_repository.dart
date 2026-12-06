import '../models/enums.dart';
import '../models/growth.dart';
import '../models/ops.dart';
import '../models/product.dart';
import '../repositories/admin_repository.dart';
import '../repositories/auth_repository.dart';
import 'api_client.dart';

class RemoteAdminRepository implements AdminRepository {
  RemoteAdminRepository(this._api);

  final ApiClient _api;

  @override
  Future<List<AdminVendor>> vendors({String? status}) async {
    final data = await _api.get(
      '/admin/vendors',
      query: status == null ? null : {'status': status},
    );
    return _mapList(data['vendors'], AdminVendor.fromJson);
  }

  @override
  Future<AdminVendor> verifyVendor(String vendorId) async {
    final data = await _api.post('/admin/vendors/$vendorId/verify');
    return AdminVendor.fromJson(data['vendor'] as Map<String, dynamic>);
  }

  @override
  Future<AdminVendor> rejectVendor(
    String vendorId, {
    required String reason,
  }) async {
    final data = await _api.post(
      '/admin/vendors/$vendorId/reject',
      body: {'reason': reason},
    );
    return AdminVendor.fromJson(data['vendor'] as Map<String, dynamic>);
  }

  @override
  Future<AdminVendor> suspendVendor(
    String vendorId, {
    required String reason,
  }) async {
    final data = await _api.post(
      '/admin/vendors/$vendorId/suspend',
      body: {'reason': reason},
    );
    return AdminVendor.fromJson(data['vendor'] as Map<String, dynamic>);
  }

  @override
  Future<List<PlatformUser>> users({
    String query = '',
    Role? role,
    AccountStatus? status,
  }) async {
    final params = <String, String>{};
    if (query.trim().isNotEmpty) params['query'] = query.trim();
    if (role != null) params['role'] = role.wire;
    if (status != null) params['status'] = status.wire;

    final data = await _api.get(
      '/admin/users',
      query: params.isEmpty ? null : params,
    );
    return _mapList(data['users'], PlatformUser.fromJson);
  }

  @override
  Future<PlatformUser> setUserStatus(
    String userId,
    AccountStatus status, {
    String? reason,
  }) async {
    final data = await _api.patch(
      '/admin/users/$userId/status',
      body: {
        'status': status.wire,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
    return PlatformUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  @override
  Future<String> resetUserPassword(String userId, {String? reason}) async {
    final data = await _api.post(
      '/admin/users/$userId/reset-password',
      body: {
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
    final temporary = data['temporary_password'] as String?;
    if (temporary == null || temporary.isEmpty) {
      throw const ApiException(
        code: 'server_error',
        messageKey: 'stateErrorBody',
      );
    }
    return temporary;
  }

  @override
  Future<List<OpsLogEntry>> logs({OpsLogType? type}) async {
    final data = await _api.get(
      '/admin/logs',
      query: type == null ? null : {'type': type.wire},
    );
    return _mapList(data['logs'], OpsLogEntry.fromJson);
  }

  @override
  Future<AdminOverview> overview() async {
    final data = await _api.get('/admin/overview');
    final json = data['overview'] as Map<String, dynamic>;

    final week = ((json['week'] as List<dynamic>?) ?? const [])
        .map((item) {
          final map = item as Map<String, dynamic>;
          return TrendPoint(
            day: DateTime.tryParse(map['day'] as String? ?? '') ??
                DateTime.now(),
            value: (map['value'] as num?)?.toDouble() ?? 0,
          );
        })
        .toList();

    return AdminOverview(
      gmv30: (json['gmv30'] as num?)?.toInt() ?? 0,
      commission30: (json['commission30'] as num?)?.toInt() ?? 0,
      activeUsers: (json['activeUsers'] as num?)?.toInt() ?? 0,
      newUsers7: (json['newUsers7'] as num?)?.toInt() ?? 0,
      orders30: (json['orders30'] as num?)?.toInt() ?? 0,
      pendingApprovals: (json['pendingApprovals'] as num?)?.toInt() ?? 0,
      openIssues: (json['openIssues'] as num?)?.toInt() ?? 0,
      vendors: (json['vendors'] as num?)?.toInt() ?? 0,
      week: week,
    );
  }

  @override
  Future<List<AdminProduct>> products() async {
    final data = await _api.get('/admin/products');
    return _mapList(data['products'], (json) {
      return AdminProduct(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        shopName: json['shop_name'] as String? ?? '',
        category: json['category'] as String? ?? '',
        price: (json['price'] as num?)?.toInt() ?? 0,
        stock: (json['stock'] as num?)?.toInt() ?? 0,
        hidden: json['hidden'] as bool? ?? false,
      );
    });
  }

  /// Waiting on the staff-console change that adds `GET /admin/orders` to the
  /// API; until that lands the console has no order list to show.
  @override
  Future<List<Order>> allOrders() async {
    final data = await _api.get('/admin/orders');
    return _mapList(data['orders'], Order.fromJson);
  }

  /// The counters live under `auction` and the two lists beside it, so the
  /// model is assembled here rather than mapped from one nested object.
  @override
  Future<AdminAuction> auction() async {
    final data = await _api.get('/admin/auction');
    return AdminAuction.fromJson({
      ...(data['auction'] as Map<String, dynamic>? ?? const {}),
      'recent_sales': data['recent_sales'] ?? const [],
      'awaiting_bids': data['awaiting_bids'] ?? const [],
    });
  }

  @override
  Future<List<ManagedNewsSource>> sources() async {
    final data = await _api.get('/admin/sources');
    return _mapList(data['sources'], ManagedNewsSource.fromJson);
  }

  /// Creates when the source is new and updates when it is not: the server
  /// decides from the id, so the screen does not have to know which it is doing.
  @override
  Future<ManagedNewsSource> saveSource(ManagedNewsSource source) async {
    final data = await _api.post('/admin/sources', body: source.toJson());
    return ManagedNewsSource.fromJson(data['source'] as Map<String, dynamic>);
  }

  @override
  Future<ManagedNewsSource> toggleSource(String sourceId, bool active) async {
    final data = await _api.patch(
      '/admin/sources/$sourceId/active',
      body: {'active': active},
    );
    return ManagedNewsSource.fromJson(data['source'] as Map<String, dynamic>);
  }

  @override
  Future<void> removeSource(String sourceId) async {
    await _api.delete('/admin/sources/$sourceId');
  }

  @override
  Future<CollectionSchedule> schedule() async {
    final data = await _api.get('/admin/schedule');
    return _scheduleFrom(data['schedule'] as Map<String, dynamic>);
  }

  @override
  Future<CollectionSchedule> setSchedule({
    required int intervalHours,
    required bool enabled,
  }) async {
    final data = await _api.put(
      '/admin/schedule',
      body: {'interval_hours': intervalHours, 'enabled': enabled},
    );
    return _scheduleFrom(data['schedule'] as Map<String, dynamic>);
  }

  @override
  Future<OpsLogEntry> runNow() async {
    final data = await _api.post('/admin/collect');
    return OpsLogEntry.fromJson(data['log'] as Map<String, dynamic>);
  }

  @override
  Future<List<AdminContent>> content() async {
    final data = await _api.get('/admin/content');
    return _mapList(data['items'], _contentFrom);
  }

  @override
  Future<AdminContent> setContentHidden(String contentId, bool hidden) async {
    final data = await _api.patch(
      '/admin/content/$contentId/hidden',
      body: {'hidden': hidden},
    );
    return _contentFrom(data['item'] as Map<String, dynamic>);
  }

  @override
  Future<AdminProduct> setProductHidden(String productId, bool hidden) async {
    final data = await _api.patch(
      '/admin/products/$productId/hidden',
      body: {'hidden': hidden},
    );
    final json = data['product'] as Map<String, dynamic>;
    return AdminProduct(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      shopName: json['shop_name'] as String? ?? '',
      category: json['category'] as String? ?? '',
      price: (json['price'] as num?)?.toInt() ?? 0,
      stock: (json['stock'] as num?)?.toInt() ?? 0,
      hidden: json['hidden'] as bool? ?? false,
    );
  }

  @override
  Future<AdminSettings> settings() async {
    final data = await _api.get('/admin/settings');
    return _settingsFrom(data['settings'] as Map<String, dynamic>);
  }

  @override
  Future<AdminSettings> saveSettings(AdminSettings settings) async {
    final data = await _api.put(
      '/admin/settings',
      body: {
        'commission_percent': settings.commissionPercent,
        'auto_approve_farmers': settings.autoApproveFarmers,
        'maintenance': settings.maintenance,
        'support_phone': settings.supportPhone,
        'broadcast_banner': settings.broadcastBanner,
      },
    );
    return _settingsFrom(data['settings'] as Map<String, dynamic>);
  }

  CollectionSchedule _scheduleFrom(Map<String, dynamic> json) =>
      CollectionSchedule(
        intervalHours: (json['interval_hours'] as num?)?.toInt() ?? 24,
        enabled: json['enabled'] as bool? ?? true,
        nextRunAt:
            DateTime.tryParse(json['next_run_at'] as String? ?? '') ??
                DateTime.now(),
      );

  AdminContent _contentFrom(Map<String, dynamic> json) => AdminContent(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        author: json['author'] as String? ?? '',
        kind: json['kind'] as String? ?? 'news',
        status: json['status'] as String? ?? '',
        publishedAt:
            DateTime.tryParse(json['published_at'] as String? ?? '') ??
                DateTime.now(),
        hidden: json['hidden'] as bool? ?? false,
      );

  AdminSettings _settingsFrom(Map<String, dynamic> json) => AdminSettings(
        commissionPercent: (json['commission_percent'] as num?)?.toInt() ?? 0,
        autoApproveFarmers: json['auto_approve_farmers'] as bool? ?? false,
        maintenance: json['maintenance'] as bool? ?? false,
        supportPhone: json['support_phone'] as String? ?? '',
        broadcastBanner: json['broadcast_banner'] as String? ?? '',
      );

  List<T> _mapList<T>(
    Object? value,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    return ((value as List<dynamic>?) ?? const [])
        .map((item) => fromJson(item as Map<String, dynamic>))
        .toList();
  }
}
