import 'package:agrisense/core/providers/session_provider.dart';
import 'package:agrisense/core/providers/settings_provider.dart';
import 'package:agrisense/core/theme/app_theme.dart';
import 'package:agrisense/data/mock/mock_repositories.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/models/product.dart';
import 'package:agrisense/data/models/user.dart';
import 'package:agrisense/data/providers.dart';
import 'package:agrisense/data/repositories/market_repository.dart';
import 'package:agrisense/features/market/market_screen.dart';
import 'package:agrisense/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A shop restocked, and the farmer's shelf still showed the old number.
///
/// The list provider was a plain `FutureProvider`, so once the market had been
/// opened its answer was cached for the rest of the session: walking away and
/// coming back re-rendered the same rows without asking the server. The screen
/// also had no way to ask — no refresh button, no pull-to-refresh.
///
/// Both are pinned here. The fake counts calls, because "it refreshed" is not
/// something a rendered pixel can prove.
const _farmer = AppUser(
  id: 'usr-0001',
  name: 'আব্দুল করিম',
  mobile: '01711000001',
  role: Role.farmer,
  status: AccountStatus.active,
  district: 'ঢাকা',
);

/// A shelf that changes between reads.
///
/// Counting calls alone let both tests pass while the screen kept showing the
/// first answer: the refresh could fire and the result go nowhere. The name
/// changes on every read so the assertion can be about what is on screen.
class _CountingMarket extends MockMarketRepository {
  int calls = 0;

  static const first = 'প্রথম পণ্য';
  static const second = 'নতুন পণ্য';

  @override
  Future<List<Product>> products({ProductQuery? query}) async {
    calls++;
    final base = (await super.products(query: query)).first;
    return [
      Product(
        id: base.id,
        name: calls == 1 ? first : second,
        nameBn: calls == 1 ? first : second,
        category: base.category,
        price: base.price,
        stock: base.stock,
        inStock: base.inStock,
        vendor: base.vendor,
      ),
    ];
  }
}

late SharedPreferences _prefs;

/// A shell whose container outlives the page inside it.
///
/// The second test has to keep the provider container alive while the market
/// unmounts — a plain `ProviderScope` disposes its container along with the
/// subtree, which would re-fetch for reasons that have nothing to do with
/// autoDispose and would make the test pass either way.
Widget _host(ProviderContainer container, Widget home) => UncontrolledProviderScope(
      container: container,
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
        home: home,
      ),
    );

ProviderContainer _container(MarketRepository repo) {
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(_prefs),
      currentUserProvider.overrideWithValue(_farmer),
      marketRepositoryProvider.overrideWithValue(repo),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// The market animates its ambience forever, so this pumps fixed frames rather
/// than settling.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(tester.view.resetDevicePixelRatio);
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

  testWidgets('the refresh button asks the server again', (tester) async {
    _phone(tester);
    final repo = _CountingMarket();

    await tester.pumpWidget(_host(_container(repo), const MarketScreen()));
    await _settle(tester);

    final first = repo.calls;
    expect(first, greaterThan(0), reason: 'the shelf should load once');

    final l = AppL10n.of(tester.element(find.byType(MarketScreen)));
    await tester.tap(find.byTooltip(l.actionRefresh));
    await _settle(tester);

    expect(
      repo.calls,
      greaterThan(first),
      reason: 'the refresh button has to re-read the shelf',
    );

    // The request is not the point; the new shelf is.
    expect(find.text(_CountingMarket.first), findsNothing);
    expect(find.text(_CountingMarket.second), findsOneWidget);
  });

  testWidgets('leaving the market and coming back re-reads it',
      (tester) async {
    _phone(tester);
    final repo = _CountingMarket();
    final container = _container(repo);

    await tester.pumpWidget(_host(container, const MarketScreen()));
    await _settle(tester);
    final first = repo.calls;

    // The farmer shell routes each tab to its own page, so walking to another
    // tab unmounts this screen — exactly what these swaps stand in for. The
    // container is the same one throughout.
    await tester.pumpWidget(_host(container, const SizedBox.shrink()));
    await tester.pumpWidget(_host(container, const MarketScreen()));
    await _settle(tester);

    expect(
      repo.calls,
      greaterThan(first),
      reason: 'a restock must show up without the farmer knowing to pull down',
    );
    expect(find.text(_CountingMarket.first), findsNothing);
    expect(find.text(_CountingMarket.second), findsOneWidget);
  });
}
