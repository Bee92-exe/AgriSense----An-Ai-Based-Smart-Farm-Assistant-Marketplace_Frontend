import 'package:agrisense/core/voice/speaker.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter_test/flutter_test.dart';

/// A device engine that offers one voice per gender, the way iOS does.
///
/// The point of the test is the *selection*, so everything that only talks to a
/// platform channel is a no-op that records what it was asked for.
class _FakeTts extends FlutterTts {
  _FakeTts(this.voices);

  final List<Map<String, String>> voices;
  Map<String, String>? chosenVoice;
  String? spoken;

  @override
  Future<dynamic> get getVoices async => voices;

  @override
  Future<dynamic> setVoice(Map<String, String> voice) async {
    chosenVoice = voice;
  }

  @override
  Future<dynamic> setLanguage(String language) async {}

  @override
  Future<dynamic> setPitch(double pitch) async {}

  @override
  Future<dynamic> setSpeechRate(double rate) async {}

  @override
  Future<dynamic> setVolume(double volume) async {}

  @override
  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion) async {}

  @override
  Future<dynamic> speak(String text, {bool focus = false}) async {
    spoken = text;
  }

  @override
  Future<dynamic> stop() async {}
}

void main() {
  // FlutterTts registers a method-call handler in its constructor, which needs
  // a binding before the fake subclass can even be built.
  TestWidgetsFlutterBinding.ensureInitialized();

  // iOS 13+ labels each voice with AVSpeechSynthesisVoiceGender, which the
  // plugin forwards as the case name. The names alone do not say.
  final iosVoices = <Map<String, String>>[
    {'name': 'Samantha', 'locale': 'en-us', 'gender': 'female'},
    {'name': 'Daniel', 'locale': 'en-us', 'gender': 'male'},
  ];

  test('picks the male voice the platform labels as male', () async {
    final tts = _FakeTts(iosVoices);
    final speaker = TtsSpeaker(tts: tts, voiceGender: () => 'male');

    await speaker.speak('hello', languageCode: 'en');

    // "Samantha" carries no gender in its name, so name matching alone would
    // have picked her for a male preference.
    expect(tts.chosenVoice?['name'], 'Daniel');
  });

  test('picks the female voice when female is chosen', () async {
    final tts = _FakeTts(iosVoices);
    final speaker = TtsSpeaker(tts: tts, voiceGender: () => 'female');

    await speaker.speak('hello', languageCode: 'en');

    expect(tts.chosenVoice?['name'], 'Samantha');
  });

  test('re-reads the preference, so a change applies to the next answer',
      () async {
    var gender = 'female';
    final tts = _FakeTts(iosVoices);
    final speaker = TtsSpeaker(tts: tts, voiceGender: () => gender);

    await speaker.speak('first', languageCode: 'en');
    expect(tts.chosenVoice?['name'], 'Samantha');

    gender = 'male';
    await speaker.speak('second', languageCode: 'en');
    // The voice cache must not pin the first resolution for the session.
    expect(tts.chosenVoice?['name'], 'Daniel');
  });

  test('falls back to the only voice when the platform has no matching one',
      () async {
    final tts = _FakeTts([
      {'name': 'Samantha', 'locale': 'en-us', 'gender': 'female'},
    ]);
    final speaker = TtsSpeaker(tts: tts, voiceGender: () => 'male');

    await speaker.speak('hello', languageCode: 'en');

    // Speaking in the wrong gender beats not speaking at all.
    expect(tts.chosenVoice?['name'], 'Samantha');
    expect(tts.spoken, 'hello');
  });

  test('reads the numeric labels older engines report', () async {
    final tts = _FakeTts([
      {'name': 'Samantha', 'locale': 'en-us', 'gender': '2'},
      {'name': 'Daniel', 'locale': 'en-us', 'gender': '1'},
    ]);
    final speaker = TtsSpeaker(tts: tts, voiceGender: () => 'male');

    await speaker.speak('hello', languageCode: 'en');

    expect(tts.chosenVoice?['name'], 'Daniel');
  });

  test('an unspecified label falls through to the name', () async {
    // Android sends no label at all and iOS sends "unspecified" for the voices
    // it cannot classify, so the name heuristic has to still be reached. Two
    // candidates are needed for the test to mean anything: with one, the picker
    // returns it whether or not the heuristic ever ran.
    final tts = _FakeTts([
      {'name': 'Bangla Voice', 'locale': 'bn-bd', 'gender': 'unspecified'},
      {'name': 'Bangla Male', 'locale': 'bn-bd', 'gender': 'unspecified'},
    ]);
    final speaker = TtsSpeaker(tts: tts, voiceGender: () => 'male');

    await speaker.speak('hello', languageCode: 'bn');

    // Only the name says which of the two is male, so picking the second one is
    // what proves the label was ignored rather than obeyed.
    expect(tts.chosenVoice?['name'], 'Bangla Male');
    expect(tts.spoken, 'hello');
  });

  test('a Bangla voice with no label stays feminine', () async {
    // The app has always read Bangla in a female voice, and Google's Bangla
    // voice carries no gender in its name, so the locale itself has to count as
    // feminine — otherwise a male preference would take it by default.
    //
    // The male-named voice comes first on purpose: if the locale heuristic were
    // dropped, neither candidate would match and the picker would fall back to
    // the first one, so this ordering is what makes the test able to fail.
    final tts = _FakeTts([
      {'name': 'Bangla Male', 'locale': 'bn-bd', 'gender': 'unspecified'},
      {'name': 'Bangla Voice', 'locale': 'bn-bd', 'gender': 'unspecified'},
    ]);
    final speaker = TtsSpeaker(tts: tts, voiceGender: () => 'female');

    await speaker.speak('hello', languageCode: 'bn');

    expect(tts.chosenVoice?['name'], 'Bangla Voice');
  });
}
