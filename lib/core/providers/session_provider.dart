import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/user.dart';
import '../../data/providers.dart';
import '../../data/repositories/auth_repository.dart';
import 'settings_provider.dart';

/// The signed-in user, or null.
///
/// Riverpod's `AsyncValue` is used rather than a hand-rolled loading flag so
/// every screen gets loading/error/data handling from the same shape, and a
/// failed login is an `AsyncError` the form can read directly instead of a
/// separate error field that can drift out of sync.
class SessionNotifier extends AsyncNotifier<AppUser?> {
  @override
  Future<AppUser?> build() async {
    final user = await ref.read(authRepositoryProvider).restoreSession();
    await _seedVoice(user);
    return user;
  }

  /// Copies the account's voice into the device cache.
  ///
  /// The account is authoritative — it is what the server synthesises with — but
  /// the speech request carries the cached value, so without this a second phone
  /// would keep speaking in whatever voice it last cached while the settings
  /// screen showed a different one. Awaited rather than fired and forgotten so
  /// the toggle never flashes the old value before settling.
  Future<void> _seedVoice(AppUser? user) async {
    if (user == null) return;
    if (ref.read(settingsProvider).voiceGender == user.voiceGender) return;
    try {
      await ref.read(settingsProvider.notifier).setVoiceGender(user.voiceGender);
    } catch (_) {
      // A failed cache write must not fail the session. The user is signed in and
      // the account still holds the real preference; the worst case is that this
      // phone speaks in its cached voice until the next successful restore.
    }
  }

  Future<void> login({required String mobile, required String password}) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).login(
            mobile: mobile,
            password: password,
          ),
    );
    await _seedVoice(state.value);
  }

  Future<AppUser?> register(RegisterRequest request) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).register(request),
    );
    state = result;
    await _seedVoice(result.value);
    return result.value;
  }

  Future<void> requestPasswordReset(String mobile) async {
    await ref.read(authRepositoryProvider).requestPasswordReset(mobile);
  }

  Future<bool> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    try {
      await ref.read(authRepositoryProvider).resetPassword(
            token: token,
            newPassword: newPassword,
          );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = const AsyncValue.data(null);
  }

  /// Applies a profile edit the server has already accepted.
  void replaceUser(AppUser user) => state = AsyncValue.data(user);

  /// Saves the profile this role owns and adopts the server's reply.
  ///
  /// The reply, not the form, becomes the session: the server lowercases enums
  /// and may normalise the text, and a later screen reading the session must see
  /// what was actually stored.
  Future<AppUser> saveProfile({
    String? name,
    String? district,
    String? farmSize,
    String? businessName,
    String? specialization,
  }) async {
    // Who was signed in when the request started. A save that lands after a
    // sign-out must not put the account back: the router reads this state, and
    // restoring a user whose tokens were just cleared opens their shell with no
    // credentials.
    final startedAs = state.value?.id;

    final user = await ref
        .read(authRepositoryProvider)
        .updateProfile(
          name: name,
          district: district,
          farmSize: farmSize,
          businessName: businessName,
          specialization: specialization,
        );

    if (startedAs == null || state.value?.id != startedAs) return user;
    state = AsyncValue.data(user);
    return user;
  }

  /// Uploads a new profile photo and puts its URL into the session so the home
  /// header and the profile card both redraw without a restart.
  Future<AppUser> saveAvatar({
    required List<int> bytes,
    required String filename,
  }) async {
    final startedAs = state.value?.id;

    final user = await ref
        .read(authRepositoryProvider)
        .uploadAvatar(bytes: bytes, filename: filename);

    if (startedAs == null || state.value?.id != startedAs) return user;
    state = AsyncValue.data(user);
    return user;
  }
}

final sessionProvider =
    AsyncNotifierProvider<SessionNotifier, AppUser?>(SessionNotifier.new);

/// Convenience for widgets that only care about "is anyone signed in".
final currentUserProvider = Provider<AppUser?>(
  (ref) => ref.watch(sessionProvider).value,
);
