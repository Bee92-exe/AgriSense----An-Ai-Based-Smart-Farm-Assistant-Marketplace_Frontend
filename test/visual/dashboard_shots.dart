import 'dart:io';

import 'package:agrisense/core/providers/session_provider.dart';
import 'package:agrisense/core/providers/settings_provider.dart';
import 'package:agrisense/core/theme/app_scroll_behavior.dart';
import 'package:agrisense/core/theme/app_theme.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/models/user.dart';
import 'package:agrisense/features/admin/admin_home_screen.dart';
import 'package:agrisense/features/admin/admin_news_screens.dart';
import 'package:agrisense/features/admin/admin_screens.dart';
import 'package:agrisense/features/advisory/advisory_screen.dart';
import 'package:agrisense/features/assistant/assistant_screen.dart';
import 'package:agrisense/features/crop_advice/calendar_screen.dart';
import 'package:agrisense/features/crop_advice/crop_advice_screen.dart';
import 'package:agrisense/features/diagnosis/history_screen.dart';
import 'package:agrisense/features/expert/expert_home_screen.dart';
import 'package:agrisense/features/expert/expert_screens.dart';
import 'package:agrisense/features/market/orders_screen.dart';
import 'package:agrisense/features/news/news_list_screen.dart';
import 'package:agrisense/features/vendor/vendor_screens.dart';
import 'package:agrisense/features/weather/weather_screen.dart';
import 'package:agrisense/features/home/farm_snapshot_screen.dart';
import 'package:agrisense/features/home/home_screen.dart';
import 'package:agrisense/features/market/market_screen.dart';
import 'package:agrisense/features/profile/edit_profile_screen.dart';
import 'package:agrisense/features/produce/auction_screen.dart';
import 'package:agrisense/features/produce/farmer_produce_screen.dart';
import 'package:agrisense/features/profile/profile_screen.dart';
import 'package:agrisense/features/vendor/vendor_home_screen.dart';
import 'package:agrisense/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Renders each role's dashboard to a PNG so the UI can be reviewed as pixels
/// rather than as a widget tree.
///
/// Regenerate after a change:
///
/// ```bash
/// flutter test test/visual/dashboard_shots.dart --update-goldens
/// ```
///
/// The images land in `test/visual/goldens/` and are git-ignored: they are a
/// review artefact, not a regression assertion. Data comes from the mock
/// repositories, so a shot is only a statement about layout and hierarchy.
late SharedPreferences _prefs;

const _farmer = AppUser(
  id: 'usr-0001',
  name: 'আব্দুল করিম',
  mobile: '01711000001',
  role: Role.farmer,
  status: AccountStatus.active,
  district: 'ঢাকা',
);

const _vendor = AppUser(
  id: 'usr-0002',
  name: 'রহিম মিয়া',
  mobile: '01711000002',
  role: Role.vendor,
  status: AccountStatus.active,
  district: 'গাজীপুর',
  vendor: VendorProfile(
    shopName: 'রহিম কৃষি ভাণ্ডার',
    verificationStatus: 'verified',
  ),
);

const _expert = AppUser(
  id: 'usr-0003',
  name: 'ড. নাসরিন আক্তার',
  mobile: '01711000003',
  role: Role.expert,
  status: AccountStatus.active,
  district: 'ঢাকা',
);

const _admin = AppUser(
  id: 'usr-0004',
  name: 'সিস্টেম অ্যাডমিন',
  mobile: '01711000004',
  role: Role.admin,
  status: AccountStatus.active,
  district: 'ঢাকা',
);

Future<void> _loadFonts() async {
  final loader = FontLoader('HindSiliguri');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/HindSiliguri-$weight.ttf'));
  }
  await loader.load();

  // Without this every icon is an empty square in a golden, which hides exactly
  // the alignment problems a screenshot is meant to catch.
  // FLUTTER_ROOT is not exported to `flutter test`, so fall back to the SDK that
  // is running this test: <root>/bin/cache/dart-sdk/bin/dart.exe.
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  if (flutterRoot.isNotEmpty) {
    final icons = File(
      '${flutterRoot.replaceAll(r'\\', '/')}'
      '/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
    if (icons.existsSync()) {
      final iconLoader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
      await iconLoader.load();
    }
  }
}

Widget _host(Widget screen, AppUser user) => ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(_prefs),
        currentUserProvider.overrideWithValue(user),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('bn'),
        scrollBehavior: const AppScrollBehavior(),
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

/// The mocks answer in 300–1500 ms; steady pumping is cheaper than waiting for
/// every FutureProvider to settle by name.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _loadFonts();
    await initializeDateFormatting('bn');
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  Future<void> shot(
    WidgetTester tester,
    String name,
    Widget screen,
    AppUser user,
  ) async {
    // Taller than a phone on purpose: the shot has to show the whole screen,
    // not the first viewport of it.
    tester.view.physicalSize = const Size(390 * 2, 2400 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_host(screen, user));
    await _settle(tester);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  testWidgets('farmer dashboard', (tester) async {
    await shot(tester, 'farmer_home', const HomeScreen(), _farmer);
  });

  testWidgets('farmer snapshot page', (tester) async {
    await shot(
      tester,
      'farmer_snapshot',
      const FarmSnapshotScreen(),
      _farmer,
    );
  });

  testWidgets('market', (tester) async {
    await shot(tester, 'farmer_market', const MarketScreen(), _farmer);
  });

  testWidgets('farmer produce desk', (tester) async {
    await shot(tester, 'farmer_produce', const FarmerProduceScreen(), _farmer);
  });

  testWidgets('vendor auction', (tester) async {
    await shot(tester, 'vendor_auction', const AuctionScreen(), _vendor);
  });

  testWidgets('crop advice', (tester) async {
    await shot(tester, 'farmer_crop_advice', const CropAdviceScreen(), _farmer);
  });

  testWidgets('farmer profile', (tester) async {
    await shot(tester, 'farmer_profile', const ProfileScreen(), _farmer);
  });

  testWidgets('profile editor', (tester) async {
    await shot(
      tester,
      'farmer_edit_profile',
      const EditProfileScreen(),
      _farmer,
    );
  });

  testWidgets('news list', (tester) async {
    await shot(tester, 'farmer_news', const NewsListScreen(), _farmer);
  });

  testWidgets('weather', (tester) async {
    await shot(tester, 'farmer_weather', const WeatherScreen(), _farmer);
  });

  testWidgets('orders', (tester) async {
    await shot(tester, 'farmer_orders', const OrdersScreen(), _farmer);
  });

  testWidgets('assistant', (tester) async {
    await shot(tester, 'farmer_assistant', const AssistantScreen(), _farmer);
  });

  testWidgets('diagnosis history', (tester) async {
    await shot(tester, 'farmer_history', const HistoryScreen(), _farmer);
  });

  testWidgets('crop calendar', (tester) async {
    await shot(
      tester,
      'farmer_calendar',
      // The screen takes the wire crop name, not the enum: it is also reached
      // from a deep link.
      const CalendarScreen(crop: 'rice'),
      _farmer,
    );
  });

  testWidgets('advisory articles', (tester) async {
    await shot(tester, 'farmer_advisory', const AdvisoryScreen(), _farmer);
  });

  testWidgets('vendor dashboard', (tester) async {
    await shot(tester, 'vendor_home', const VendorHomeScreen(), _vendor);
  });

  testWidgets('vendor products', (tester) async {
    await shot(tester, 'vendor_products', const VendorProductsScreen(), _vendor);
  });

  testWidgets('vendor orders', (tester) async {
    await shot(tester, 'vendor_orders', const VendorOrdersScreen(), _vendor);
  });

  testWidgets('vendor business', (tester) async {
    await shot(tester, 'vendor_business', const VendorBusinessScreen(), _vendor);
  });

  testWidgets('expert dashboard', (tester) async {
    await shot(tester, 'expert_home', const ExpertHomeScreen(), _expert);
  });

  testWidgets('expert reviews', (tester) async {
    await shot(tester, 'expert_reviews', const ExpertReviewsScreen(), _expert);
  });

  testWidgets('expert questions', (tester) async {
    await shot(tester, 'expert_questions', const ExpertQuestionsScreen(), _expert);
  });

  testWidgets('expert studio', (tester) async {
    await shot(tester, 'expert_studio', const ExpertStudioScreen(), _expert);
  });

  testWidgets('expert knowledge', (tester) async {
    await shot(
      tester,
      'expert_knowledge',
      const ExpertKnowledgeScreen(),
      _expert,
    );
  });

  testWidgets('expert news desk', (tester) async {
    await shot(tester, 'expert_news', const ExpertNewsScreen(), _expert);
  });

  testWidgets('expert consultations', (tester) async {
    await shot(
      tester,
      'expert_consultations',
      const ExpertConsultationsScreen(),
      _expert,
    );
  });

  testWidgets('admin dashboard', (tester) async {
    await shot(tester, 'admin_home', const AdminHomeScreen(), _admin);
  });

  testWidgets('admin approvals', (tester) async {
    await shot(tester, 'admin_approvals', const AdminApprovalsScreen(), _admin);
  });

  testWidgets('admin monitor', (tester) async {
    await shot(tester, 'admin_monitor', const AdminMonitorScreen(), _admin);
  });

  testWidgets('admin system', (tester) async {
    await shot(tester, 'admin_system', const AdminSystemScreen(), _admin);
  });

  testWidgets('admin accounts', (tester) async {
    await shot(tester, 'admin_users', const AdminUsersScreen(), _admin);
  });

  testWidgets('admin sources', (tester) async {
    await shot(tester, 'admin_sources', const AdminSourcesScreen(), _admin);
  });

  testWidgets('admin logs', (tester) async {
    await shot(tester, 'admin_logs', const AdminLogsScreen(), _admin);
  });
}
