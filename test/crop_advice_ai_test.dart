import 'package:agrisense/core/providers/session_provider.dart';
import 'package:agrisense/core/providers/settings_provider.dart';
import 'package:agrisense/core/router/app_router.dart';
import 'package:agrisense/core/theme/app_theme.dart';
import 'package:agrisense/core/voice/speaker.dart';
import 'package:agrisense/core/voice/speech_recognizer.dart';
import 'package:agrisense/data/models/crop.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/models/user.dart';
import 'package:agrisense/data/providers.dart';
import 'package:agrisense/data/repositories/crop_repository.dart';
import 'package:agrisense/features/crop_advice/crop_advice_screen.dart';
import 'package:agrisense/features/voice/voice_controller.dart';
import 'package:agrisense/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the advice screen shows now that the answer comes from a model.
///
/// Three things are worth pinning, and none of them is cosmetic:
///
///   - the card shows the corpus photo and description, because a farmer who
///     knows the crop by sight should not have to read a name to recognise it;
///   - the calendar is offered only for a crop the calendar actually has data
///     for — a button that opens rice's calendar from a jute card is a lie;
///   - a failed answer says so and offers a retry, because there is no
///     rule-table fallback behind it any more.
const _farmer = AppUser(
  id: 'usr-0001',
  name: 'আব্দুল করিম',
  mobile: '01711000001',
  role: Role.farmer,
  status: AccountStatus.active,
  district: 'বগুড়া',
);

class _SilentRecognizer implements SpeechRecognizer {
  @override
  bool get isListening => false;

  @override
  Future<bool> prepare() async => false;

  @override
  Future<void> start({
    required void Function(SpeechHeard) onHeard,
    required void Function(double level) onLevel,
    required void Function() onDone,
    Duration listenFor = const Duration(seconds: 15),
  }) async =>
      onDone();

  @override
  Future<void> cancel() async {}
}

/// Answers with whatever it is told to, including a failure.
class _ScriptedCrops implements CropRepository {
  _ScriptedCrops({required this.advice, this.failure, this.failOnce = false});

  final CropAdvice advice;
  final Object? failure;

  /// When true, only the first recommendation fails; a retry then succeeds,
  /// so the retry action and the recovery can both be exercised.
  final bool failOnce;
  bool _hasFailed = false;

  @override
  Future<CropAdvice> recommend({
    required String district,
    required String soilType,
    required String season,
  }) async {
    if (failure != null) {
      if (failOnce) {
        if (!_hasFailed) {
          _hasFailed = true;
          throw failure!;
        }
      } else {
        throw failure!;
      }
    }
    return advice;
  }

  @override
  Future<List<CropAdvice>> savedRecommendations() async => const [];

  @override
  Future<List<String>> soilTypes() async => const ['দোআঁশ', 'এঁটেল', 'বালু', 'পলি', 'লবণাক্ত'];

  @override
  Future<List<String>> seasons() async => Seasons.all;

  @override
  Future<List<String>> districts() async => const ['বগুড়া', 'ঢাকা'];

  @override
  Future<CropCalendar> calendar(CropType crop) async =>
      CropCalendar(crop: crop, windows: const []);
}

CropAdvice _advice() => CropAdvice(
      id: 'adv-1',
      weatherIncluded: true,
      district: 'বগুড়া',
      soilType: 'দোআঁশ',
      season: Seasons.rabi,
      createdAt: DateTime.now(),
      results: const [
        // A modelled crop: the calendar link belongs on this card.
        CropRecommendation(
          rank: 1,
          cropKey: 'potato',
          nameBn: 'আলু',
          nameEn: 'Potato',
          descriptionBn: 'শীতকালের সবচেয়ে লাভজনক ফসলগুলোর একটি — সময় কম, দাম ভালো।',
          imageUrl: 'https://example.test/potato.jpg',
          imageCredit: 'উইকিমিডিয়া কমন্স',
          reasonBn: 'বগুড়া জেলা আলু চাষের প্রধান এলাকা এবং কার্তিক মাসে বপনের সময়।',
          score: 0.77,
          crop: CropType.potato,
        ),
        // Not modelled by the calendar, and must not offer one.
        CropRecommendation(
          rank: 2,
          cropKey: 'mustard',
          nameBn: 'সরিষা',
          nameEn: 'Mustard',
          descriptionBn: 'ধান কাটার পর জমি ফেলে না রেখে সরিষা চাষ করলে কম খরচে বাড়তি আয় হয়।',
          imageUrl: 'https://example.test/mustard.jpg',
          imageCredit: 'উইকিমিডিয়া কমন্স',
          reasonBn: 'দোআঁশ মাটিতে সরিষা ভালো হয় এবং সময় কম লাগে, তাই পরের ফসল দ্রুত লাগানো যায়।',
          score: 0.76,
        ),
        // A saved answer from before the pipeline: no name, no photo.
        CropRecommendation(
          rank: 3,
          cropKey: 'rice',
          nameBn: '',
          reasonBn: 'পুরোনো উত্তরে শুধু ফসলের কোড ছিল, নাম ছিল না।',
          score: 0.6,
          crop: CropType.rice,
        ),
      ],
    );

late SharedPreferences _prefs;

Widget _host(CropRepository repo, {Locale locale = const Locale('bn')}) =>
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(_prefs),
        currentUserProvider.overrideWithValue(_farmer),
        speakerProvider.overrideWithValue(const SilentSpeaker()),
        speechRecognizerProvider.overrideWithValue(_SilentRecognizer()),
        cropRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: locale,
        localizationsDelegates: const [
          AppL10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppL10n.supportedLocales,
        home: const CropAdviceScreen(),
      ),
    );

Future<void> _settle(WidgetTester tester, {int steps = 10}) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// Fills the form and presses the button, the way a farmer reaches the answer.
/// The soil chip keeps the server's Bangla soil name in either language;
/// the button and the results heading follow the screen's locale.
Future<void> _ask(WidgetTester tester,
    {Locale locale = const Locale('bn')}) async {
  await tester.pumpWidget(
    _host(_ScriptedCrops(advice: _advice()), locale: locale),
  );
  await _settle(tester);
  final l = AppL10n.of(tester.element(find.byType(CropAdviceScreen)));
  await tester.tap(find.text('দোআঁশ'));
  await _settle(tester, steps: 2);
  await tester.ensureVisible(find.text(l.adviceAction));
  await _settle(tester, steps: 2);
  await tester.tap(find.text(l.adviceAction));
  await _settle(tester);
  await tester.ensureVisible(find.text(l.adviceResultsTitle));
  await _settle(tester, steps: 2);
}

/// A top pick the calendar has no data for. Offering its button would open
/// rice's calendar from a mustard card, which is a worse answer than none.
CropAdvice _adviceWithUnmodelledTop() {
  final base = _advice();
  return CropAdvice(
    id: base.id,
    weatherIncluded: base.weatherIncluded,
    district: base.district,
    soilType: base.soilType,
    season: base.season,
    createdAt: base.createdAt,
    results: [base.results[1], base.results[0], base.results[2]],
  );
}

/// The photo shown inside one card, found by that card's crop key. A
/// collection-level assertion would still pass if two cards swapped photos.
String? _cardImageUrl(String cropKey) {
  final card = find.byKey(ValueKey('crop-advice-card-$cropKey'));
  final images = find.descendant(of: card, matching: find.byType(Image));
  expect(images, findsOneWidget,
      reason: 'the $cropKey card must show exactly one photo');
  final image = (images.evaluate().single.widget as Image).image;
  return image is NetworkImage ? image.url : null;
}

/// A router-enabled host for navigation tests: the advice screen on one
/// route, and a marker screen — not the real calendar — on the calendar
/// route, so a tap can be asserted by destination rather than by label.
Widget _routerHost(CropRepository repo) => ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(_prefs),
        currentUserProvider.overrideWithValue(_farmer),
        speakerProvider.overrideWithValue(const SilentSpeaker()),
        speechRecognizerProvider.overrideWithValue(_SilentRecognizer()),
        cropRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp.router(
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
        routerConfig: GoRouter(
          initialLocation: Routes.cropAdvice,
          routes: [
            GoRoute(
              path: Routes.cropAdvice,
              builder: (_, _) => const CropAdviceScreen(),
            ),
            GoRoute(
              path: '${Routes.calendar}/:crop',
              builder: (_, state) => Scaffold(
                body: Center(
                  child: Text('CALENDAR ${state.pathParameters['crop']}'),
                ),
              ),
            ),
          ],
        ),
      ),
    );

/// Fills the form and presses the button inside the router host, the way a
/// farmer reaches the answer.
Future<void> _askRouter(WidgetTester tester, CropRepository repo) async {
  await tester.pumpWidget(_routerHost(repo));
  await _settle(tester);
  await tester.tap(find.text('দোআঁশ'));
  await _settle(tester, steps: 2);
  await tester.ensureVisible(find.text('পরামর্শ দিন'));
  await _settle(tester, steps: 2);
  await tester.tap(find.text('পরামর্শ দিন'));
  await _settle(tester);
  await tester.ensureVisible(find.text('আপনার জন্য তিনটি ফসল'));
  await _settle(tester, steps: 2);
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

  testWidgets('each card shows the stored name, photo and description',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _ask(tester);

    expect(find.text('আলু'), findsOneWidget);
    expect(find.text('সরিষা'), findsOneWidget);
    expect(find.textContaining('শীতকালের সবচেয়ে লাভজনক'), findsOneWidget);
    expect(find.textContaining('ধান কাটার পর জমি ফেলে'), findsOneWidget);
    // The model's half of the answer is still the reason.
    expect(find.textContaining('বগুড়া জেলা আলু চাষের প্রধান এলাকা'), findsOneWidget);

    // Two photos, and one card with none — the third is a saved answer from
    // before the corpus existed, and it still renders.
    expect(find.byType(Image), findsNWidgets(2));
    // Counting images would still pass if both cards showed the same photo,
    // or if the photos were swapped. Bind each card to the URL the corpus
    // gave it, so a swapped assignment fails.
    expect(_cardImageUrl('potato'), 'https://example.test/potato.jpg');
    expect(_cardImageUrl('mustard'), 'https://example.test/mustard.jpg');
    expect(find.textContaining('উইকিমিডিয়া কমন্স'), findsOneWidget);
    // That legacy card falls back to the modelled crop's own label.
    expect(find.text('ধান'), findsOneWidget);
  });

  testWidgets('an English screen shows the English crop name',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _ask(tester, locale: const Locale('en'));

    // The name is the one field the corpus stores in both languages, so
    // an English screen shows it; the description and reason stay Bangla,
    // because the corpus stores them in Bangla only.
    expect(find.text('Potato'), findsOneWidget);
    expect(find.text('Mustard'), findsOneWidget);
    expect(find.text('আলু'), findsNothing);
    expect(find.text('সরিষা'), findsNothing);
    // The legacy card has no corpus name in either language, so it falls
    // back to the localised crop label.
    expect(find.text('Rice'), findsOneWidget);
    expect(find.textContaining('শীতকালের সবচেয়ে লাভজনক'), findsOneWidget);
  });

  testWidgets('the calendar is offered once, and only for a crop it has',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _ask(tester);

    final l = AppL10n.of(tester.element(find.byType(CropAdviceScreen)));
    // The header button for the top pick, plus the link inside the top
    // card only. The lower-ranked rice card carries no link, even though
    // the calendar knows rice: only the top pick opens a calendar.
    expect(find.text(l.adviceCalendar), findsNWidgets(2));
  });

  testWidgets('no calendar button when the top pick has no calendar',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(_ScriptedCrops(advice: _adviceWithUnmodelledTop())));
    await _settle(tester);
    await tester.tap(find.text('দোআঁশ'));
    await _settle(tester, steps: 2);
    await tester.ensureVisible(find.text('পরামর্শ দিন'));
    await _settle(tester, steps: 2);
    await tester.tap(find.text('পরামর্শ দিন'));
    await _settle(tester);
    await tester.ensureVisible(find.text('আপনার জন্য তিনটি ফসল'));
    await _settle(tester, steps: 2);

    final l = AppL10n.of(tester.element(find.byType(CropAdviceScreen)));
    // No card carries the link and there is no header button: the top
    // pick has no calendar, so no lower-ranked card may offer one either.
    expect(find.text(l.adviceCalendar), findsNothing);
    expect(
      find.widgetWithText(FilledButton, l.adviceCalendar),
      findsNothing,
      reason: 'the calendar button must not appear for a crop it cannot fill',
    );
  });

  testWidgets('tapping the top card opens its calendar', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _askRouter(tester, _ScriptedCrops(advice: _advice()));

    await tester.ensureVisible(
      find.byKey(const ValueKey('crop-advice-card-potato')),
    );
    await tester.tap(find.byKey(const ValueKey('crop-advice-card-potato')));
    await _settle(tester);

    expect(find.text('CALENDAR potato'), findsOneWidget);
  });

  testWidgets('tapping a lower card does not navigate', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _askRouter(tester, _ScriptedCrops(advice: _advice()));

    // The rice card is lower-ranked and modelled by the calendar, so a
    // label-only test would miss it becoming tappable.
    await tester.ensureVisible(
      find.byKey(const ValueKey('crop-advice-card-rice')),
    );
    await tester.tap(find.byKey(const ValueKey('crop-advice-card-rice')));
    await _settle(tester);

    expect(find.textContaining('CALENDAR'), findsNothing);
    expect(find.text('আলু'), findsOneWidget);
  });

  testWidgets('no card navigates when the top pick has no calendar',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _askRouter(
      tester,
      _ScriptedCrops(advice: _adviceWithUnmodelledTop()),
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('crop-advice-card-mustard')),
    );
    await tester.tap(find.byKey(const ValueKey('crop-advice-card-mustard')));
    await _settle(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('crop-advice-card-potato')),
    );
    await tester.tap(find.byKey(const ValueKey('crop-advice-card-potato')));
    await _settle(tester);

    expect(find.textContaining('CALENDAR'), findsNothing);
    expect(find.text('সরিষা'), findsOneWidget);
  });

  testWidgets('a failed answer says so, and retry recovers the answer',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // The first attempt fails; a retry must then succeed, so the test
    // exercises the retry action instead of only the failure text.
    await tester.pumpWidget(
      _host(_ScriptedCrops(
        advice: _advice(),
        failure: Exception('gemini down'),
        failOnce: true,
      )),
    );
    await _settle(tester);
    await tester.tap(find.text('দোআঁশ'));
    await _settle(tester, steps: 2);
    await tester.ensureVisible(find.text('পরামর্শ দিন'));
    await _settle(tester, steps: 2);
    await tester.tap(find.text('পরামর্শ দিন'));
    await _settle(tester);

    final l = AppL10n.of(tester.element(find.byType(CropAdviceScreen)));
    await tester.ensureVisible(find.text(l.adviceFailedTitle));
    await _settle(tester, steps: 2);

    expect(find.text(l.adviceFailedTitle), findsOneWidget);
    expect(find.text(l.adviceFailedBody), findsOneWidget);
    // Nothing was substituted for the answer: no cards, no crop names.
    expect(find.text('আপনার জন্য তিনটি ফসল'), findsNothing);
    expect(find.text('আলু'), findsNothing);
    // The localised retry action is still there to tap.
    expect(find.text(l.actionRetry), findsOneWidget);

    await tester.tap(find.text(l.actionRetry));
    await _settle(tester);
    await tester.ensureVisible(find.text('আপনার জন্য তিনটি ফসল'));
    await _settle(tester, steps: 2);

    expect(find.text('আলু'), findsOneWidget);
    expect(find.text(l.adviceFailedTitle), findsNothing);
  });
}
