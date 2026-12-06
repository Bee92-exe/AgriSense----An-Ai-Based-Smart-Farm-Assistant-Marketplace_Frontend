import 'package:agrisense/core/providers/session_provider.dart';
import 'package:agrisense/core/providers/settings_provider.dart';
import 'package:agrisense/core/theme/app_theme.dart';
import 'package:agrisense/core/widgets/app_button.dart';
import 'package:agrisense/core/widgets/app_card.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/models/produce.dart';
import 'package:agrisense/data/models/user.dart';
import 'package:agrisense/data/providers.dart';
import 'package:agrisense/features/produce/auction_screen.dart';
import 'package:agrisense/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The auction grid used to keep a sold lot on screen with a live bid button:
/// the server stopped returning it, but nothing asked the server again. The card
/// is now rendered from `status`, and a sold lot gets a closing summary instead
/// of a control that cannot work.

const _vendor = AppUser(
  id: 'usr-0100',
  name: 'সবুজ কৃষি ভাণ্ডার',
  mobile: '01811000001',
  role: Role.vendor,
  status: AccountStatus.active,
  district: 'ঢাকা',
);

late SharedPreferences _prefs;

CropLot _lot({
  required String id,
  required String title,
  required String status,
  int? soldPrice,
  DateTime? soldAt,
  String? buyerName,
}) =>
    CropLot(
      id: id,
      title: title,
      district: 'বগুড়া',
      quantityMaund: 3,
      askingPricePerMaund: 1200,
      status: status,
      expiresAt: DateTime.now().add(const Duration(days: 2)),
      farmerName: 'রহিম উদ্দিন',
      soldPricePerMaund: soldPrice,
      soldAt: soldAt,
      buyerName: buyerName,
    );

Widget _host({
  required ProduceFeed feed,
  List<CropLot> history = const [],
}) =>
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(_prefs),
        currentUserProvider.overrideWithValue(_vendor),
        auctionFeedProvider.overrideWith((ref) async => feed),
        produceSalesProvider.overrideWith((ref) async => const <CropSale>[]),
        auctionHistoryProvider.overrideWith((ref) async => history),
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
        home: const AuctionScreen(),
      ),
    );

Future<void> _settle(WidgetTester tester, {int steps = 6}) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Leaves the tree so the screen's ticker and poll timers are cancelled before
/// the test ends; a pending periodic timer fails a widget test.
Future<void> _teardown(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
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

  testWidgets('a sold lot shows its closing price and offers no bid',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(
        feed: ProduceFeed(
          window: AuctionWindow(
            open: true,
            startsAt: DateTime.now(),
            endsAt: DateTime.now().add(const Duration(hours: 1)),
          ),
          lots: [
            _lot(id: 'open-1', title: 'সোনালিকা ধান', status: 'ACTIVE'),
            _lot(
              id: 'sold-1',
              title: 'ডায়মন্ড আলু',
              status: 'SOLD',
              soldPrice: 1450,
              soldAt: DateTime.now().subtract(const Duration(hours: 2)),
            ),
          ],
        ),
      ),
    );
    await _settle(tester);

    // Both cards are on the grid: the sold one is news for a day, not clutter.
    expect(find.text('সোনালিকা ধান'), findsOneWidget);
    expect(find.text('ডায়মন্ড আলু'), findsOneWidget);

    // Scoped to each card. A global count of one would still pass with the
    // button on the sold card and none on the open one.
    final openCard = find.ancestor(
      of: find.text('সোনালিকা ধান'),
      matching: find.byType(AppCard),
    );
    final soldCard = find.ancestor(
      of: find.text('ডায়মন্ড আলু'),
      matching: find.byType(AppCard),
    );

    expect(
      find.descendant(of: openCard, matching: find.text('দাম দিন')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: soldCard, matching: find.text('দাম দিন')),
      findsNothing,
    );
    // And the sold card states its price rather than a live one.
    expect(
      find.descendant(of: soldCard, matching: find.text('বিক্রির দাম')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: soldCard, matching: find.text('১,৪৫০ ৳')),
      findsOneWidget,
    );

    await _teardown(tester);
  });

  testWidgets('the archive tab lists what has left the grid', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(
        feed: ProduceFeed(
          window: const AuctionWindow(open: false),
          lots: [_lot(id: 'open-1', title: 'সোনালিকা ধান', status: 'ACTIVE')],
        ),
        history: [
          _lot(
            id: 'old-1',
            title: 'পুরনো পাট',
            status: 'SOLD',
            soldPrice: 2100,
            soldAt: DateTime.now().subtract(const Duration(days: 3)),
          ),
          _lot(id: 'old-2', title: 'মেয়াদোত্তীর্ণ গম', status: 'EXPIRED'),
        ],
      ),
    );
    await _settle(tester);

    await tester.tap(find.text('নিলাম ইতিহাস'));
    await _settle(tester);

    expect(find.text('পুরনো পাট'), findsOneWidget);
    expect(find.text('মেয়াদোত্তীর্ণ গম'), findsOneWidget);
    // The live lot belongs to the other tab.
    expect(find.text('সোনালিকা ধান'), findsNothing);

    await _teardown(tester);
  });

  testWidgets('a closed window says so instead of dimming a bid button',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(
        feed: ProduceFeed(
          window: AuctionWindow(
            open: false,
            nextOpenAt: DateTime.now().add(const Duration(hours: 1)),
          ),
          lots: [_lot(id: 'open-1', title: 'সোনালিকা ধান', status: 'ACTIVE')],
        ),
      ),
    );
    await _settle(tester);

    expect(find.text('দাম দেওয়ার সময় নেই'), findsOneWidget);
    expect(find.text('নিলাম এখন বন্ধ'), findsOneWidget);

    // The label alone would still pass with a live button, which is the bug the
    // closed state exists to prevent: a tap that opens a sheet the server refuses.
    final card = find.ancestor(
      of: find.text('সোনালিকা ধান'),
      matching: find.byType(AppCard),
    );
    final button = tester.widget<AppButton>(
      find.descendant(of: card, matching: find.byType(AppButton)),
    );
    expect(button.onPressed, isNull);

    await _teardown(tester);
  });
}
