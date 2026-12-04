import 'dart:io';

import 'package:agrisense/core/providers/session_provider.dart';
import 'package:agrisense/core/providers/settings_provider.dart';
import 'package:agrisense/core/theme/app_scroll_behavior.dart';
import 'package:agrisense/core/theme/app_theme.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/models/user.dart';
import 'package:agrisense/features/admin/admin_home_screen.dart';
import 'package:agrisense/features/crop_advice/crop_advice_screen.dart';
import 'package:agrisense/features/expert/expert_home_screen.dart';
import 'package:agrisense/features/home/farm_snapshot_screen.dart';
import 'package:agrisense/features/home/home_screen.dart';
import 'package:agrisense/features/market/market_screen.dart';
import 'package:agrisense/features/profile/edit_profile_screen.dart';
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

  testWidgets('vendor dashboard', (tester) async {
    await shot(tester, 'vendor_home', const VendorHomeScreen(), _vendor);
  });

  testWidgets('expert dashboard', (tester) async {
    await shot(tester, 'expert_home', const ExpertHomeScreen(), _expert);
  });

  testWidgets('admin dashboard', (tester) async {
    await shot(tester, 'admin_home', const AdminHomeScreen(), _admin);
  });
}
