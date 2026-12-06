import 'package:agrisense/core/providers/session_provider.dart';
import 'package:agrisense/core/providers/settings_provider.dart';
import 'package:agrisense/core/theme/app_theme.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/models/user.dart';
import 'package:agrisense/features/home/farmer_snapshot.dart';
import 'package:agrisense/features/home/market_watch_card.dart';
import 'package:agrisense/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An ellipsis is not an overflow, so the layout tests could not see a taka
/// amount disappearing on a 320dp phone. These tests measure the rendered
/// width of every money label against the width it needs at 1.3x Bangla.
const _farmer = AppUser(
  id: 'usr-0001',
  name: 'Abdul Karim',
  mobile: '01711000001',
  role: Role.farmer,
  status: AccountStatus.active,
  district: 'Dhaka',
);

late SharedPreferences _prefs;

Widget _host(Widget card) => ProviderScope(
  overrides: [
    sharedPreferencesProvider.overrideWithValue(_prefs),
    currentUserProvider.overrideWithValue(_farmer),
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
    home: Scaffold(body: SingleChildScrollView(child: card)),
  ),
);

Future<void> _pump(WidgetTester tester, Widget card) async {
  tester.view.physicalSize = const Size(320, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(_host(card));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.pumpAndSettle();
}

void _expectMoneyFits(WidgetTester tester) {
  var checked = 0;
  for (final element in find.byType(Text).evaluate()) {
    final render = element.renderObject as RenderParagraph;
    final text = render.text.toPlainText();
    if (!text.contains('৳')) continue;
    checked++;
    final needed = render.getMaxIntrinsicWidth(double.infinity);
    expect(
      render.size.width + 1,
      greaterThanOrEqualTo(needed),
      reason:
          '"$text" needs ${needed.toStringAsFixed(1)}dp but has '
          '${render.size.width.toStringAsFixed(1)}dp',
    );
  }
  expect(checked, greaterThan(0), reason: 'the card must show money');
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

  testWidgets('the earnings total fits on a 320dp phone at 1.3x', (
    tester,
  ) async {
    await _pump(tester, const AuctionSalesCard());
    _expectMoneyFits(tester);
  });

  testWidgets('every market price fits on a 320dp phone at 1.3x', (
    tester,
  ) async {
    await _pump(tester, const MarketWatchCard());
    _expectMoneyFits(tester);
  });
}
