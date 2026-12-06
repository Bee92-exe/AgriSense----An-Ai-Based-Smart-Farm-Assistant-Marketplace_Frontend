import 'package:agrisense/core/providers/session_provider.dart';
import 'package:agrisense/core/providers/settings_provider.dart';
import 'package:agrisense/core/theme/app_theme.dart';
import 'package:agrisense/core/utils/formatters.dart';
import 'package:agrisense/data/mock/mock_repositories.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/models/product.dart';
import 'package:agrisense/data/models/produce.dart';
import 'package:agrisense/data/models/user.dart';
import 'package:agrisense/data/providers.dart';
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

Future<void> _pump(
  WidgetTester tester,
  Widget card, {
  Size size = const Size(320, 720),
}) async {
  tester.view.physicalSize = size;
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

/// A price label can be as wide as its text while spilling over the next bar.
/// Compare it with the bar it belongs to, not just with its own intrinsic size.
void _expectBarPricesFit(WidgetTester tester, int count) {
  for (var i = 0; i < count; i++) {
    final bar = find.byKey(ValueKey('viz-bar-$i'));
    final width = tester.getSize(bar).width;
    final column = find
        .ancestor(of: bar, matching: find.byType(Expanded))
        .first;
    for (final element
        in find
            .descendant(of: column, matching: find.byType(Text))
            .evaluate()) {
      final text = (element.widget as Text).data ?? '';
      if (!text.contains('৳')) continue;
      final render = element.renderObject as RenderParagraph;
      expect(
        render.size.width,
        lessThanOrEqualTo(width + 1),
        reason:
            '"$text" (${render.size.width.toStringAsFixed(1)}dp) '
            'spills over a ${width.toStringAsFixed(1)}dp bar',
      );
    }
  }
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
    const total = 13800;
    await _pump(
      tester,
      ProviderScope(
        overrides: [
          produceSummaryProvider.overrideWith(
            (ref) async => ProduceSummary(
              total: total,
              quantityMaund: 12,
              salesCount: 1,
              liveLots: 2,
              byDay: [
                ProduceDayTotal(
                  day: '2026-06-12',
                  total: total,
                  quantityMaund: 12,
                  count: 1,
                ),
              ],
            ),
          ),
        ],
        child: const AuctionSalesCard(),
      ),
    );
    expect(
      find.text(AppFormat('bn').taka(total)),
      findsWidgets,
      reason: 'the exact earnings total must be on screen',
    );
    _expectMoneyFits(tester);
  });

  testWidgets('every market price fits on a 320dp phone at 1.3x', (
    tester,
  ) async {
    final catalogue = await tester.runAsync(
      () => MockMarketRepository().products(),
    );
    final base = catalogue!.first;
    const prices = [10000, 12000, 15000, 20000];
    final shown = [
      for (var i = 0; i < prices.length; i++)
        Product(
          id: 'p-$i',
          name: 'Listing $i',
          category: base.category,
          price: prices[i],
          stock: 10,
          inStock: true,
          vendor: base.vendor,
        ),
    ];
    await _pump(
      tester,
      ProviderScope(
        overrides: [marketFeedProvider.overrideWith((ref) async => shown)],
        child: const MarketWatchCard(),
      ),
    );
    for (final price in prices) {
      expect(
        find.text(AppFormat('bn').taka(price)),
        findsWidgets,
        reason: 'the exact price $price must be on screen',
      );
    }
    _expectMoneyFits(tester);
    _expectBarPricesFit(tester, 4);
  });

  testWidgets('prices still fit on a 360dp phone at 1.3x', (tester) async {
    final catalogue = await tester.runAsync(
      () => MockMarketRepository().products(),
    );
    final base = catalogue!.first;
    const prices = [10000, 12000, 15000, 20000];
    final shown = [
      for (var i = 0; i < prices.length; i++)
        Product(
          id: 'p-$i',
          name: 'Listing $i',
          category: base.category,
          price: prices[i],
          stock: 10,
          inStock: true,
          vendor: base.vendor,
        ),
    ];
    await _pump(
      tester,
      ProviderScope(
        overrides: [marketFeedProvider.overrideWith((ref) async => shown)],
        child: const MarketWatchCard(),
      ),
      size: const Size(360, 780),
    );
    for (final price in prices) {
      expect(find.text(AppFormat('bn').taka(price)), findsWidgets);
    }
    _expectMoneyFits(tester);
    _expectBarPricesFit(tester, 4);
  });

  testWidgets('the earnings total fits at the old 320dp breakpoint', (
    tester,
  ) async {
    const total = 13800;
    await _pump(
      tester,
      ProviderScope(
        overrides: [
          produceSummaryProvider.overrideWith(
            (ref) async => ProduceSummary(
              total: total,
              quantityMaund: 12,
              salesCount: 1,
              liveLots: 2,
              byDay: [
                ProduceDayTotal(
                  day: '2026-06-12',
                  total: total,
                  quantityMaund: 12,
                  count: 1,
                ),
              ],
            ),
          ),
        ],
        child: const AuctionSalesCard(),
      ),
      size: const Size(360, 780),
    );
    expect(find.text(AppFormat('bn').taka(total)), findsWidgets);
    _expectMoneyFits(tester);
  });

  testWidgets('prices fit at the old 360dp breakpoint', (tester) async {
    final catalogue = await tester.runAsync(
      () => MockMarketRepository().products(),
    );
    final base = catalogue!.first;
    const prices = [100000, 120000, 150000, 200000];
    final shown = [
      for (var i = 0; i < prices.length; i++)
        Product(
          id: 'p-$i',
          name: 'Listing $i',
          category: base.category,
          price: prices[i],
          stock: 10,
          inStock: true,
          vendor: base.vendor,
        ),
    ];
    await _pump(
      tester,
      ProviderScope(
        overrides: [marketFeedProvider.overrideWith((ref) async => shown)],
        child: const MarketWatchCard(),
      ),
      size: const Size(400, 860),
    );
    for (final price in prices) {
      expect(find.text(AppFormat('bn').taka(price)), findsWidgets);
    }
    _expectMoneyFits(tester);
    _expectBarPricesFit(tester, 4);
  });
}
