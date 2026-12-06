import 'package:agrisense/core/providers/session_provider.dart';
import 'package:agrisense/core/providers/settings_provider.dart';
import 'package:agrisense/core/theme/app_theme.dart';
import 'package:agrisense/core/widgets/app_button.dart';
import 'package:agrisense/data/mock/mock_repositories.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/models/product.dart';
import 'package:agrisense/data/models/user.dart';
import 'package:agrisense/data/providers.dart';
import 'package:agrisense/data/repositories/market_repository.dart';
import 'package:agrisense/features/market/order_confirm_sheet.dart';
import 'package:agrisense/features/market/product_detail_screen.dart';
import 'package:agrisense/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The shelf can be refreshed, but a listing opened before a restock used to
/// keep its cached "out of stock" detail forever. The detail provider is now
/// auto-disposed, so reopening a closed listing asks the server again.
const _farmer = AppUser(
  id: 'usr-0001',
  name: 'আব্দুল করিম',
  mobile: '01711000001',
  role: Role.farmer,
  status: AccountStatus.active,
  district: 'Dhaka',
);

late SharedPreferences _prefs;

Widget _host(ProviderContainer container, Widget home) =>
    UncontrolledProviderScope(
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

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _RestockingMarket extends MockMarketRepository {
  _RestockingMarket(this.base);

  final Product base;
  bool restocked = false;

  @override
  Future<Product> product(String id) async {
    final stock = restocked ? 10 : 0;
    return Product(
      id: base.id,
      name: base.name,
      nameBn: base.nameBn,
      category: base.category,
      price: base.price,
      stock: stock,
      inStock: stock > 0,
      vendor: base.vendor,
      description: base.description ?? 'seed',
      imageUrl: base.imageUrl,
      activeIngredient: base.activeIngredient,
      targetDiseases: base.targetDiseases,
    );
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

  testWidgets('a restocked listing becomes orderable when reopened', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.view.resetDevicePixelRatio);
    final catalogue = await tester.runAsync(
      () => MockMarketRepository().products(),
    );
    final repo = _RestockingMarket(catalogue!.first);
    final container = _container(repo);
    const id = 'detail-1';

    await tester.pumpWidget(
      _host(container, const ProductDetailScreen(productId: id)),
    );
    await _settle(tester);
    final l = AppL10n.of(tester.element(find.byType(ProductDetailScreen)));
    AppButton orderButton() =>
        tester.widget<AppButton>(find.widgetWithText(AppButton, l.orderNow));
    expect(
      orderButton().isEnabled,
      isFalse,
      reason: 'the seeded listing starts out of stock',
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, l.orderNow))
          .onPressed,
      isNull,
      reason: 'a disabled button must not open the order sheet',
    );

    // The farmer leaves the listing, the vendor restocks, then it is reopened.
    // The container outlives the screen, so a cached provider would persist.
    await tester.pumpWidget(_host(container, const SizedBox.shrink()));
    await _settle(tester);
    repo.restocked = true;
    await tester.pumpWidget(
      _host(container, const ProductDetailScreen(productId: id)),
    );
    await _settle(tester);

    expect(
      orderButton().isEnabled,
      isTrue,
      reason: 'the reopened listing must read the restocked product',
    );
    await tester.ensureVisible(find.widgetWithText(AppButton, l.orderNow));
    await tester.tap(find.widgetWithText(AppButton, l.orderNow));
    await tester.pumpAndSettle();
    expect(
      find.byType(OrderConfirmSheet),
      findsOneWidget,
      reason: 'Order Now must open the confirmation sheet',
    );
  });
}
