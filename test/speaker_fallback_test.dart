import 'package:flutter_test/flutter_test.dart';

import 'package:agrisense/core/voice/server_speaker.dart';
import 'package:agrisense/core/voice/speaker.dart';

/// Records what it was asked to say and reports whether it managed it.
class _FakeSpeaker implements Speaker {
  _FakeSpeaker({this.available = true, this.succeeds = true});

  final bool available;
  final bool succeeds;
  int calls = 0;
  final List<String> heard = [];

  @override
  bool get isAvailable => available;

  @override
  Future<bool> speak(String text, {required String languageCode}) async {
    calls += 1;
    heard.add(text);
    return succeeds;
  }

  @override
  Future<void> stop() async {}
}

void main() {
  group('FallbackSpeaker', () {
    test('uses the device voice when the server plays nothing', () async {
      // The server speaker stays *available* here: a playback failure is about
      // one attempt, not the session. Reading only the flag is what left the
      // phone silent with a perfectly good device voice installed.
      final primary = _FakeSpeaker(succeeds: false);
      final fallback = _FakeSpeaker();
      final speaker = FallbackSpeaker(primary: primary, fallback: fallback);

      final heard = await speaker.speak('আলুর দাম', languageCode: 'bn');

      expect(heard, isTrue);
      expect(primary.calls, 1);
      expect(fallback.calls, 1);
    });

    test('does not double-speak when the server works', () async {
      final primary = _FakeSpeaker();
      final fallback = _FakeSpeaker();
      final speaker = FallbackSpeaker(primary: primary, fallback: fallback);

      final heard = await speaker.speak('আলুর দাম', languageCode: 'bn');

      expect(heard, isTrue);
      expect(primary.calls, 1);
      expect(fallback.calls, 0);
    });

    test('goes straight to the device voice when the server is unavailable', () async {
      final primary = _FakeSpeaker(available: false);
      final fallback = _FakeSpeaker();
      final speaker = FallbackSpeaker(primary: primary, fallback: fallback);

      final heard = await speaker.speak('আলুর দাম', languageCode: 'bn');

      expect(heard, isTrue);
      expect(primary.calls, 0);
      expect(fallback.calls, 1);
    });

    test('reports silence when neither voice can speak', () async {
      final speaker = FallbackSpeaker(
        primary: _FakeSpeaker(succeeds: false),
        fallback: _FakeSpeaker(succeeds: false),
      );

      expect(await speaker.speak('আলুর দাম', languageCode: 'bn'), isFalse);
    });

    test('a period-separated answer is spoken to the end', () async {
      // The chunker split only on Bangla sentence ends, so an answer written
      // with periods was one enormous "sentence" — and everything past five
      // hundred characters was dropped instead of spoken.
      final device = _FakeSpeaker();
      final speaker = FallbackSpeaker(
        primary: _FakeSpeaker(succeeds: false),
        fallback: device,
      );

      final sentences = List.generate(30, (i) => 'This is sentence number $i.');
      await speaker.speak(sentences.join(' '), languageCode: 'en');

      expect(device.heard.join(' '), contains('sentence number 29'));
    });
  });
}
