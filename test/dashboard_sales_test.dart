import 'package:agrisense/core/providers/session_provider.dart';
import 'package:agrisense/core/providers/settings_provider.dart';
import 'package:agrisense/core/theme/app_theme.dart';
import 'package:agrisense/core/viz/trend_chart.dart';
import 'package:agrisense/data/mock/mock_repositories.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/models/produce.dart';
import 'package:agrisense/data/providers.dart';
import 'package:agrisense/data/models/user.dart';
import 'package:agrisense/core/utils/formatters.dart';
import 'package:agrisense/features/home/farmer_snapshot.dart';
import 'package:agrisense/features/home/market_watch_card.dart';
import 'package:agrisense/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Two dashboard cards answer "what did the harvest earn" and "what does the
/// haat charge", and both of them draw bars.
///
/// The price card used to draw four horizontal pills and print one price per
/// pill, which read as a progress bar rather than a chart; it is now a single
/// bar series where every bar carries its own number, because four prices are
/// four separate facts. These tests pin the two things that could silently
/// regress: the card must still show the server's totals, and no bar may be
/// drawn without its price.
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
    // English on purpose: the assertions compare rendered prices, and `bn`
    // would print them in Bengali numerals.
    locale: const Locale('en'),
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
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(_host(card));
  // The mock repositories lag by 250ms, and the bars animate in.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en', null);
    await initializeDateFormatting('bn', null);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'settings.language': 'en',
      'settings.language_chosen': true,
      'settings.consent_given': true,
    });
    _prefs = await SharedPreferences.getInstance();
  });

  testWidgets('the sales card reports the totals the server sent', (
    tester,
  ) async {
    // 24,680 is deliberately different from the 13,800 on the sales page. A
    // card that summed the visible page would print the latter and still pass
    // the old assertion.
    const serverTotal = 24680;
    await _pump(
      tester,
      ProviderScope(
        overrides: [
          produceSummaryProvider.overrideWith(
            (ref) async => ProduceSummary(
              total: serverTotal,
              quantityMaund: 9.5,
              salesCount: 2,
              liveLots: 3,
              byDay: [
                ProduceDayTotal(
                  day: '2026-06-11',
                  total: 12340,
                  quantityMaund: 4.5,
                  count: 1,
                ),
                ProduceDayTotal(
                  day: '2026-06-12',
                  total: 12340,
                  quantityMaund: 5,
                  count: 1,
                ),
              ],
            ),
          ),
        ],
        child: const AuctionSalesCard(),
      ),
    );

    final l = AppL10n.of(tester.element(find.byType(AuctionSalesCard)));

    expect(find.text(l.dashSalesTitle), findsOneWidget);
    expect(find.text(l.dashSalesEarned), findsOneWidget);
    expect(find.text(AppFormat('en').taka(serverTotal)), findsWidgets);
    expect(find.byType(VizBarChart), findsOneWidget);
  });

  testWidgets('the market card draws a bar and a price for every listing', (
    tester,
  ) async {
    // Derived from the same fixture the card reads, so the test cannot drift
    // from the seed: the four cheapest in-stock listings, dearest last.
    //
    // runAsync, not a bare await: the mock lags on a real timer, and a
    // testWidgets body runs on fake time where that timer never fires.
    final products = await tester.runAsync(
      () => MockMarketRepository().products(),
    );
    final listed = products!.where((item) => item.inStock).toList()
      ..sort((a, b) => a.price.compareTo(b.price));
    expect(
      listed.length,
      greaterThanOrEqualTo(4),
      reason:
          'the seed needs four in-stock listings for this test to mean '
          'anything',
    );
    final shown = listed.take(4).toList();

    await _pump(tester, const MarketWatchCard());

    await tester.pumpAndSettle();
    expect(find.byType(VizBarChart), findsOneWidget);
    // A zero-height bar still renders its caption and price, so the text
    // assertions alone cannot catch a chart that stopped drawing its bars.
    for (var i = 0; i < shown.length; i++) {
      expect(
        tester.getSize(find.byKey(ValueKey('viz-bar-$i'))).height,
        greaterThan(0),
        reason: '${shown[i].label('en')} needs a rendered bar',
      );
    }

    for (final product in shown) {
      expect(
        find.text(product.label('en')),
        findsWidgets,
        reason: '${product.label('en')} should be labelled under its bar',
      );
      expect(
        find.text(product.vendor.shopName),
        findsWidgets,
        reason: 'the shop that sells ${product.label('en')} should be named',
      );
      expect(
        find.text('${_grouped(product.price)} ৳'),
        findsWidgets,
        reason: 'every bar prints its own price, not just the selected one',
      );
    }
  });
}

/// `1380` -> `1,380`, matching [AppFormat.taka] for integer taka.
String _grouped(int amount) {
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return amount < 0 ? '-$buffer' : buffer.toString();
}
