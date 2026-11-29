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

  final List<String> saved = [];

  @override
  Future<AppUser> updateVoiceGender(String voiceGender) async {
    saved.add(voiceGender);
    return _farmer.copyWith(voiceGender: voiceGender);
  }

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

  @override
  Future<void> logout() => throw UnimplementedError();

  @override
  Future<AppUser?> restoreSession() async => restored;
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
    repository = _RecordingAuthRepository();
  });

  /// `signedIn` short-circuits the session provider with a fixed user. The
  /// seeding test leaves it false so the real SessionNotifier runs — otherwise
  /// the test would prove nothing about the account-to-cache copy.
  Widget host({bool signedIn = true}) => ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          if (signedIn) currentUserProvider.overrideWithValue(_farmer),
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
          home: const ProfileScreen(),
        ),
      );

  testWidgets('offers both voices and stores the one that is picked',
      (tester) async {
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    expect(find.text('Female'), findsOneWidget);
    expect(find.text('Male'), findsOneWidget);

    // The settings card is taller than the viewport, so the row has to be
    // scrolled into view before it can be tapped.
    await tester.ensureVisible(find.text('Male'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Male'));
    await tester.pumpAndSettle();

    // The tap has to reach the account, not just move the selector: a phone-only
    // change would silently revert the next time the app restores a session.
    expect(repository.saved, ['male']);
    expect(prefs.getString('settings.voice_gender'), 'male');
  });

  testWidgets('restoring a session copies the account voice onto the device',
      (tester) async {
    // A second phone: the device cache has never held a choice, but the account
    // says male. Nothing but the seeding path can make the screen show male.
    expect(prefs.getString('settings.voice_gender'), isNull);
    repository = _RecordingAuthRepository(
      restored: _farmer.copyWith(voiceGender: 'male'),
    );

    await tester.pumpWidget(host(signedIn: false));
    await tester.pumpAndSettle();

    final button = tester.widget<SegmentedButton<String>>(
      find.byType(SegmentedButton<String>).last,
    );
    expect(button.selected, {'male'});
    // And it is written through, so the next launch starts from the account's
    // voice without waiting for a restore.
    expect(prefs.getString('settings.voice_gender'), 'male');
  });
}
