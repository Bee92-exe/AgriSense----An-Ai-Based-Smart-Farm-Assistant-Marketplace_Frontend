import 'package:agrisense/core/providers/session_provider.dart';
import 'package:agrisense/core/providers/settings_provider.dart';
import 'package:agrisense/core/theme/app_theme.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/models/user.dart';
import 'package:agrisense/features/admin/admin_home_screen.dart';
import 'package:agrisense/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The auction tab on the admin monitor.
///
/// The auction had no admin surface at all: settlements happened, farmers and
/// vendors saw them, and the control room had no idea the marketplace existed.
/// It is read-only by design — an admin watches the block, they do not bid — so
/// what is worth pinning is that the tab exists, that it shows the platform's
/// numbers, and that it survives the narrowest phone at Bangla 1.3x.
const _admin = AppUser(
  id: 'usr-0004',
  name: 'প্ল্যাটফর্ম অ্যাডমিন',
  mobile: '01711000004',
  role: Role.admin,
  status: AccountStatus.active,
  district: 'ঢাকা',
);

late SharedPreferences _prefs;

Widget _host(Widget screen) => ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(_prefs),
        currentUserProvider.overrideWithValue(_admin),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('bn'),
        localizationsDelegates: const [
          AppL10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppL10n.supportedLocales,
        home: screen,
      ),
    );

/// Pumps the monitor, switches to the auction tab, and returns any overflow the
/// layout produced along the way.
Future<List<String>> _openAuction(WidgetTester tester) async {
  final original = FlutterError.onError;
  final errors = <String>[];
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) {
      errors.add(details.toString());
    } else {
      original?.call(details);
    }
  };

  await tester.pumpWidget(_host(const AdminMonitorScreen()));
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 400));
  }

  final l = AppL10n.of(tester.element(find.byType(AdminMonitorScreen)));
  await tester.tap(find.text(l.adminAuctionTitle));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 400));
  }

  FlutterError.onError = original;
  return errors;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('bn', null);
    await initializeDateFormatting('en', null);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'settings.language': 'bn',
      'settings.language_chosen': true,
      'settings.consent_given': true,
    });
    _prefs = await SharedPreferences.getInstance();
  });

  testWidgets('the monitor has an auction tab that shows the platform totals',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.view.resetDevicePixelRatio);

    final errors = await _openAuction(tester);
    final l = AppL10n.of(tester.element(find.byType(AdminMonitorScreen)));

    expect(errors, isEmpty, reason: errors.join('\n'));
    expect(find.text(l.adminAuctionLive), findsOneWidget);
    expect(find.text(l.adminAuctionSoldToday), findsOneWidget);
    expect(find.text(l.adminAuctionValue), findsOneWidget);
    // A settlement from the mock ledger: farmer on the left, buyer on the
    // right, so the admin can see both sides of the trade.
    expect(
      find.textContaining('রহিম উদ্দিন → সবুজ কৃষি ভাণ্ডার'),
      findsOneWidget,
    );
    // Two lots nobody has bid on, listed by what they are asking.
    expect(find.text(l.adminAuctionWaiting), findsWidgets);
    expect(find.text('গম — বিজয়'), findsOneWidget);
  });

  testWidgets('the auction tab survives 320dp at Bangla 1.3x', (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final errors = await _openAuction(tester);

    expect(errors, isEmpty, reason: 'the auction tab overflowed:\n'
        '${errors.join('\n')}');
  });
}
