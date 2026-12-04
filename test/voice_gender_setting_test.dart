import 'dart:async';

import 'package:agrisense/core/providers/session_provider.dart';
import 'package:agrisense/core/providers/settings_provider.dart';
import 'package:agrisense/core/theme/app_theme.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/models/user.dart';
import 'package:agrisense/data/providers.dart';
import 'package:agrisense/data/repositories/auth_repository.dart';
import 'package:agrisense/features/profile/profile_screen.dart';
import 'package:agrisense/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _farmer = AppUser(
  id: 'usr-0001',
  name: 'Abdul Karim',
  mobile: '01711000001',
  role: Role.farmer,
  status: AccountStatus.active,
  district: 'Dhaka',
  farmSize: 2.5,
);

/// Records what the screen asks the server to store, so the test can tell a real
/// save from a toggle that only moved on screen.
class _RecordingAuthRepository implements AuthRepository {
  _RecordingAuthRepository({this.restored});

  /// What a cold start finds on the account, or null for "nobody signed in".
  final AppUser? restored;

  /// Every write the screen asked for, including the ones that failed. [saved]
  /// alone cannot tell "the first write failed" from "the first write was never
  /// attempted", which is the difference the retry path is about.
  final List<String> attempted = [];

  final List<String> saved = [];

  /// When set, saves wait on it — enough to interleave a logout or a second tap
  /// with a write that is still in flight.
  Completer<void>? gate;

  /// A voice whose save always fails, to exercise the retry-on-the-next-choice
  /// path without breaking the ones that should succeed.
  String? failFor;

  /// Fails every save, for the cases where two different choices have to fail.
  bool failAll = false;

  @override
  Future<AppUser> updateVoiceGender(String voiceGender) async {
    attempted.add(voiceGender);
    if (gate != null) await gate!.future;
    if (failAll || voiceGender == failFor) throw StateError('save failed');
    saved.add(voiceGender);
    return _farmer.copyWith(voiceGender: voiceGender);
  }

  @override
  Future<AppUser> updateProfile({
    String? name,
    String? district,
    String? farmSize,
    String? businessName,
    String? specialization,
  }) =>
      throw UnimplementedError();

  @override
  Future<AppUser> uploadAvatar({
    required List<int> bytes,
    required String filename,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<AppUser?> restoreSession() async => restored;

  @override
  Future<AppUser> login({required String mobile, required String password}) =>
      throw UnimplementedError();

  @override
  Future<AppUser> register(RegisterRequest request) =>
      throw UnimplementedError();

  @override
  Future<void> requestPasswordReset(String mobile) =>
      throw UnimplementedError();

  @override
  Future<void> resetPassword({
    required String token,
    required String newPassword,
  }) =>
      throw UnimplementedError();
}

void main() {
  late SharedPreferences prefs;
  late _RecordingAuthRepository repository;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'settings.language': 'en',
      'settings.language_chosen': true,
      'settings.consent_given': true,
    });
    prefs = await SharedPreferences.getInstance();
    repository = _RecordingAuthRepository(restored: _farmer);
  });

  /// Always runs the real SessionNotifier: pinning `currentUserProvider` would
  /// let these tests pass even if the saved voice never reached the session.
  ///
  /// [showProfile] lets a test take the Profile screen out of the tree while the
  /// same container stays alive, which is what tapping another tab does.
  Widget host({ValueNotifier<bool>? showProfile}) => ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          locale: const Locale('en'),
          localizationsDelegates: const [
            AppL10n.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppL10n.supportedLocales,
          home: showProfile == null
              ? const ProfileScreen()
              : ValueListenableBuilder<bool>(
                  valueListenable: showProfile,
                  builder: (_, show, _) => show
                      ? const ProfileScreen()
                      : const SizedBox.shrink(),
                ),
        ),
      );

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(ProfileScreen)));

  Future<void> pickMale(WidgetTester tester) async {
    // The settings card is taller than the viewport, so the row has to be
    // scrolled into view before it can be tapped.
    await tester.ensureVisible(find.text('Male'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Male'));
  }

  testWidgets('offers both voices and stores the one that is picked',
      (tester) async {
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    expect(find.text('Female'), findsOneWidget);
    expect(find.text('Male'), findsOneWidget);

    await pickMale(tester);
    await tester.pumpAndSettle();

    // The tap has to reach the account, not just move the selector: a phone-only
    // change would silently revert the next time the app restores a session.
    expect(repository.saved, ['male']);
    expect(prefs.getString('settings.voice_gender'), 'male');
    // And the session has to carry it, or anything else reading the signed-in
    // user would still see the old voice.
    expect(containerOf(tester).read(sessionProvider).value?.voiceGender, 'male');
  });

  testWidgets('restoring a session copies the account voice onto the device',
      (tester) async {
    // A second phone: the device cache has never held a choice, but the account
    // says male. Nothing but the seeding path can make the screen show male.
    expect(prefs.getString('settings.voice_gender'), isNull);
    repository = _RecordingAuthRepository(
      restored: _farmer.copyWith(voiceGender: 'male'),
    );

    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    final button = tester.widget<SegmentedButton<String>>(
      find.byType(SegmentedButton<String>).last,
    );
    expect(button.selected, {'male'});
    // And it is written through, so the next launch starts from the account's
    // voice without waiting for a restore.
    expect(prefs.getString('settings.voice_gender'), 'male');
  });

  testWidgets('a newer choice is still saved when an earlier one fails',
      (tester) async {
    repository.failFor = 'male';
    repository.gate = Completer<void>();

    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    await pickMale(tester);
    await tester.pump();

    // Queue a different choice while the failing one is still in flight.
    await tester.ensureVisible(find.text('Female'));
    await tester.tap(find.text('Female'));
    await tester.pump();

    repository.gate!.complete();
    await tester.pumpAndSettle();

    // The first write was really attempted and really failed; asserting only on
    // [saved] would pass just as well if Male had never been sent at all.
    expect(repository.attempted, ['male', 'female']);
    // The queued choice was attempted rather than discarded...
    expect(repository.saved, ['female']);
    // ...and because it succeeded, the account does hold the newest choice, so
    // there is nothing to warn the user about.
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a choice queued when Profile is unmounted is still saved',
      (tester) async {
    repository.gate = Completer<void>();
    final showProfile = ValueNotifier<bool>(true);
    addTearDown(showProfile.dispose);

    await tester.pumpWidget(host(showProfile: showProfile));
    await tester.pumpAndSettle();

    // The first choice starts a write that will not finish until the gate opens.
    await pickMale(tester);
    await tester.pump();

    // The second choice lands while that write is still in flight.
    await tester.ensureVisible(find.text('Female'));
    await tester.tap(find.text('Female'));
    await tester.pump();

    // The second choice is still waiting, not already sent: the drain is busy
    // with the first. Without this the test would pass even if the second save
    // had been fired immediately and never needed the queue.
    expect(repository.attempted, ['male']);

    // Another tab replaces the Profile route. Nobody is signed out, so the save
    // is still owed to the account.
    showProfile.value = false;
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsNothing);

    repository.gate!.complete();
    await tester.pumpAndSettle();

    // The queue outlived the screen: both writes reached the account, so the
    // phone and the account do not end up disagreeing about the voice.
    expect(repository.attempted, ['male', 'female']);
    expect(repository.saved, ['male', 'female']);
  });

  testWidgets('one failed sync warns once, however many taps shared it',
      (tester) async {
    repository.failAll = true;
    repository.gate = Completer<void>();

    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    // Two taps land while the first write is still in flight, so both handlers
    // wait on the same drain and both see it fail.
    await pickMale(tester);
    await tester.pump();
    await tester.ensureVisible(find.text('Female'));
    await tester.tap(find.text('Female'));
    await tester.pump();

    repository.gate!.complete();
    await tester.pump();
    // Long enough for the warning to animate in, which is when its display timer
    // starts.
    await tester.pump(const Duration(milliseconds: 500));

    // Both taps have to have reached the save and both have to have failed, or a
    // single warning would prove nothing about deduplication.
    expect(repository.attempted, ['male', 'female']);
    expect(repository.saved, isEmpty);

    expect(find.byType(SnackBar), findsOneWidget);

    // A duplicate warning would be queued behind this one and take its place
    // once it times out. Nothing takes its place.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a save that lands after logout does not sign the user back in',
      (tester) async {
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    repository.gate = Completer<void>();
    await pickMale(tester);
    await tester.pump();

    await containerOf(tester).read(sessionProvider.notifier).logout();
    await tester.pumpAndSettle();
    expect(containerOf(tester).read(sessionProvider).value, isNull);

    // The response arrives after the session is gone.
    repository.gate!.complete();
    await tester.pumpAndSettle();

    expect(containerOf(tester).read(sessionProvider).value, isNull);
  });
}
