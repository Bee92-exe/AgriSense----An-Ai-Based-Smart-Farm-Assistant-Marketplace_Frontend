import '../models/ops.dart';

/// The callback queue behind the call buttons.
///
/// Call and message buttons cannot place a call or send an SMS, so they record
/// the request. The counterparty sees it and marks it done; nothing here claims
/// that a call happened.
abstract interface class CallRepository {
  /// Requests waiting for me, and the ones I am waiting on.
  Future<(List<CallRequest>, List<CallRequest>)> mine();

  /// Records a request against an account the caller already knows the id of.
  Future<void> request({
    required String targetUserId,
    required String context,
    String? contextId,
    String channel = 'call',
    String? note,
  });

  Future<void> complete(String requestId);
}
