import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../providers/session_provider.dart';
import '../providers/settings_provider.dart';

/// One choice waiting to be written, bound to the account it was made under.
class _VoiceRequest {
  const _VoiceRequest({required this.accountId, required this.voice});

  final String accountId;
  final String voice;
}

/// Serialises the account-side voice writes.
///
/// The queue lives here rather than in the profile screen because the screen can
/// be unmounted mid-write: tapping another tab in the farmer shell replaces the
/// Profile route without signing anyone out. A queue owned by the widget would
/// be dropped along with it, and the account would keep the older voice while
/// this phone speaks the newer one — until the next session restore copied the
/// stale account value back over the device.
///
/// The provider is deliberately not `autoDispose`: it is created once and held
/// by the root container for the life of the app, so a drain always finishes.
class VoiceSync {
  VoiceSync(this._ref);

  final Ref _ref;

  /// The newest choice waiting to be written. Rapid taps coalesce onto the last
  /// choice instead of racing: two writes in flight can commit out of order, and
  /// the older one winning would leave the account on a voice the user had
  /// already moved past.
  _VoiceRequest? _queued;

  /// The drain currently running, if any, so a second tap waits for the same one
  /// instead of starting a competing loop.
  Future<bool>? _draining;

  /// Identifies the drain a save took part in. Taps that share a drain share its
  /// outcome, and they must not each report it: one failed sync is one warning.
  int _nextDrain = 0;
  int _runningDrain = 0;
  int _warnedDrain = 0;

  /// Applies the voice at once, then stores it on the account.
  ///
  /// The result says whether the account ended up on the newest choice, and
  /// which drain decided it. Callers use that only for on-screen feedback — the
  /// write itself continues whether or not anyone is still listening.
  ///
  /// [accountId] is the account that was signed in when the user tapped, not
  /// whichever account happens to be current when the request is finally sent.
  /// Passing null means nobody is signed in, so the device copy is the whole
  /// change.
  Future<({bool stored, int drain})> save({
    String? accountId,
    required String voice,
  }) {
    // The device copy is what the next speech request carries, so it is applied
    // first and without waiting: the tap has to take effect with no network.
    // Failing to cache it must not stop the account write from being attempted.
    unawaited(_cacheOnDevice(voice));

    if (accountId == null) {
      return Future.value((stored: true, drain: _runningDrain));
    }

    _queued = _VoiceRequest(accountId: accountId, voice: voice);

    var running = _draining;
    if (running == null) {
      _runningDrain = ++_nextDrain;
      running = _draining = _drain();
    }
    final drain = _runningDrain;
    return running.then((stored) => (stored: stored, drain: drain));
  }

  /// True once per failed drain, however many taps shared it.
  ///
  /// Quick changes coalesce onto one drain, so every handler that awaited it
  /// sees the same failure. Without this each of them would queue the same
  /// warning and the farmer would be told the same thing once per tap.
  bool claimWarning(({bool stored, int drain}) result) {
    if (result.stored) return false;
    if (_warnedDrain == result.drain) return false;
    _warnedDrain = result.drain;
    return true;
  }

  /// Drains queued choices one at a time, newest last.
  Future<bool> _drain() async {
    // The account holds the right voice once the newest write succeeds, so a
    // later success clears an earlier failure.
    var stored = true;
    try {
      while (_queued != null) {
        final request = _queued!;
        _queued = null;

        // The choice belongs to the account that was signed in when it was made.
        // Writing it now would change an account the user never asked to change.
        if (_currentAccountId() != request.accountId) continue;

        try {
          final updated = await _ref
              .read(authRepositoryProvider)
              .updateVoiceGender(request.voice);
          stored = true;
          // A late response must not sign a signed-out user back in, or write
          // over a different account that signed in while it was in flight.
          if (_currentAccountId() == updated.id) {
            _ref.read(sessionProvider.notifier).replaceUser(updated);
          }
        } catch (_) {
          stored = false;
          // A newer choice may still be queued. It is a separate write and worth
          // attempting: dropping it would leave the account on neither voice,
          // while the phone speaks the newer one.
          if (_queued == null) break;
        }
      }
    } catch (_) {
      // The container was torn down mid-flight (app shutdown, or a test ending).
      // There is no longer an account to write to.
      return false;
    } finally {
      _draining = null;
    }
    return stored;
  }

  /// The signed-in account, or null when nobody is or the container is gone.
  String? _currentAccountId() {
    try {
      return _ref.read(sessionProvider).value?.id;
    } catch (_) {
      return null;
    }
  }

  Future<void> _cacheOnDevice(String voice) async {
    try {
      await _ref.read(settingsProvider.notifier).setVoiceGender(voice);
    } catch (_) {
      // The device copy is what makes the next answer use the new voice; failing
      // to persist it must not stop the account write from being attempted.
    }
  }
}

final voiceSyncProvider = Provider<VoiceSync>(VoiceSync.new);
