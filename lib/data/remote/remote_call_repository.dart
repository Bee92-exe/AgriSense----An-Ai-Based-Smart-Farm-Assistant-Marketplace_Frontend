import '../models/ops.dart';
import '../repositories/call_repository.dart';
import 'api_client.dart';

class RemoteCallRepository implements CallRepository {
  RemoteCallRepository(this._api);

  final ApiClient _api;

  @override
  Future<(List<CallRequest>, List<CallRequest>)> mine() async {
    final data = await _api.get('/calls/mine');
    List<CallRequest> map(Object? value) =>
        ((value as List<dynamic>?) ?? const [])
            .map((e) => CallRequest.fromJson(e as Map<String, dynamic>))
            .toList();
    return (map(data['incoming']), map(data['outgoing']));
  }

  @override
  Future<void> request({
    required String targetUserId,
    required String context,
    String? contextId,
    String channel = 'call',
    String? note,
  }) async {
    await _api.post(
      '/calls',
      body: {
        'target_user_id': targetUserId,
        'context': context,
        'context_id': ?contextId,
        'channel': channel,
        'note': ?note,
      },
    );
  }

  @override
  Future<void> complete(String requestId) async {
    await _api.post('/calls/$requestId/done');
  }
}
