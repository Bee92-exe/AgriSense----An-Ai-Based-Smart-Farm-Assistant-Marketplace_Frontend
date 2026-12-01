import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../data/providers.dart';
import '../providers/settings_provider.dart';
import 'server_speaker.dart';

/// Reading things out loud.
///
/// Voice output is an *enhancement* everywhere it is used: the same words are on
/// screen, so a device without a Bangla voice (or with the sound muted) loses
/// nothing but the audio. Every method therefore swallows platform failures and
/// reports them through [isAvailable] instead of throwing into a build method.
abstract interface class Speaker {
  /// False when this device cannot speak — the UI then hides the speaker icon
  /// rather than offering a control that does nothing.
  bool get isAvailable;

  /// Returns whether anything was actually heard. A speaker that fails without
  /// saying so leaves [FallbackSpeaker] unable to tell "spoke" from "tried and
  /// produced silence", which is how a phone with a perfectly good device voice
  /// played nothing at all.
  Future<bool> speak(String text, {required String languageCode});

  Future<void> stop();
}

class TtsSpeaker implements Speaker {
  TtsSpeaker({FlutterTts? tts, String Function()? voiceGender})
      : _tts = tts ?? FlutterTts(),
        _voiceGender = voiceGender ?? (() => 'female');

  final FlutterTts _tts;

  /// Read on every utterance so a voice changed in Settings applies to the very
  /// next answer, including on the device voice used when the server is down.
  final String Function() _voiceGender;

  final Map<String, Map<String, String>?> _voiceCache = {};
  bool _configured = false;

  /// Optimistic until a call fails: the plugin offers no way to ask whether a
  /// voice exists, so the first failure is what tells us.
  bool _available = true;

  @override
  bool get isAvailable => _available;

  @override
  Future<bool> speak(String text, {required String languageCode}) async {
    if (text.trim().isEmpty) return false;
    final tag = languageCode == 'en' ? 'en-US' : 'bn-BD';
    try {
      await _configure(tag);
      await _tts.stop();
      await _tts.speak(text);
      return true;
    } catch (_) {
      _available = false;
      return false;
    }
  }

  /// Sets the locale *and* an explicit voice for it.
  ///
  /// Choosing the voice matters: `setLanguage('bn-BD')` alone leaves the engine
  /// on whatever voice it already had, which is how Bangla treatment steps ended
  /// up read out by an English voice. When the device has a Bangla voice it is
  /// now selected deliberately, preferring a feminine one; when it has none the
  /// call fails quietly and the screen text still carries the answer.
  Future<void> _configure(String tag) async {
    try {
      await _tts.setLanguage(tag);
    } catch (_) {
      // No Bangla engine: text still shows, so this is not fatal.
    }
    try {
      final voice = await _voiceFor(tag);
      if (voice != null) await _tts.setVoice(voice);
    } catch (_) {
      // A rejected voice must not stop playback of the fallback voice.
    }
    try {
      await _tts.setPitch(tag.startsWith('bn') ? 1.15 : 1.0);
      await _tts.setSpeechRate(0.45);
    } catch (_) {
      _available = false;
    }
    if (_configured) return;
    try {
      await _tts.awaitSpeakCompletion(true);
      await _tts.setVolume(1);
    } catch (_) {
      _available = false;
    }
    _configured = true;
  }

  /// The first voice whose locale matches and whose gender is the one asked for,
  /// preferring that gender's name and falling back to any match for the locale.
  ///
  /// The cache key includes the gender: keyed on the tag alone, the first voice
  /// resolved for a language would be reused after the user switched, so the
  /// fallback would keep speaking in the old gender.
  Future<Map<String, String>?> _voiceFor(String tag) async {
    final gender = _voiceGender();
    final key = '$tag:$gender';
    if (_voiceCache.containsKey(key)) return _voiceCache[key];
    Map<String, String>? chosen;
    try {
      final raw = await _tts.getVoices;
      final prefix = tag.split('-').first.toLowerCase();
      final candidates = <Map<String, String>>[];
      for (final entry in (raw as List?) ?? const []) {
        if (entry is! Map) continue;
        final locale =
            (entry['locale'] ?? entry['language'] ?? '').toString().toLowerCase();
        if (!locale.startsWith(prefix)) continue;
        candidates.add({
          'name': (entry['name'] ?? '').toString(),
          'locale': locale,
          // iOS 13+ labels the voice with AVSpeechSynthesisVoiceGender and the
          // plugin forwards it as "male", "female" or "unspecified". Android
          // sends nothing. It is carried when present and ignored by setVoice,
          // which reads only name and locale.
          if (entry['gender'] != null) 'gender': entry['gender'].toString(),
        });
      }
      if (candidates.isNotEmpty) {
        final wanted = gender == 'male' ? _reportsMale : _reportsFemale;
        chosen = candidates.firstWhere(wanted, orElse: () => candidates.first);
      }
    } catch (_) {
      chosen = null;
    }
    _voiceCache[key] = chosen;
    return chosen;
  }

  /// The mirror of [_isFeminine], for the phones that ship both.
  ///
  /// Deliberately conservative: a name that says neither is not claimed as male,
  /// because reading Bangla in a female voice is what this app has always done
  /// and a wrong guess would be a downgrade.
  static bool _isMasculine(Map<String, String> voice) {
    final name = (voice['name'] ?? '').toLowerCase();
    if (name.contains('female') || name.contains('woman')) return false;
    return name.contains('male') || name.contains('man');
  }

  /// Prefers the platform's own gender label, then falls back to the name.
  ///
  /// iOS 13+ reports `AVSpeechSynthesisVoiceGender`, and the plugin forwards it
  /// as the case name — `"male"`, `"female"` or `"unspecified"` — not as a
  /// number. That label is what makes voices like Daniel and Samantha resolvable
  /// at all: "Samantha" carries no gender in its name and in fact contains
  /// "man". Android reports no label, so the name heuristics below still do the
  /// work there; `"unspecified"` matches neither check and falls through to them
  /// as well.
  static bool _reportsFemale(Map<String, String> voice) {
    switch (_reportedGender(voice)) {
      case 'female':
        return true;
      case 'male':
        return false;
    }
    return _isFeminine(voice);
  }

  static bool _reportsMale(Map<String, String> voice) {
    switch (_reportedGender(voice)) {
      case 'male':
        return true;
      case 'female':
        return false;
    }
    return _isMasculine(voice);
  }

  /// The platform label, normalised, or null when there is nothing usable.
  ///
  /// The numeric forms are kept as well: some engines and older plugin builds
  /// have reported 1 = male and 2 = female, and accepting both costs nothing.
  static String? _reportedGender(Map<String, String> voice) {
    switch ((voice['gender'] ?? '').trim().toLowerCase()) {
      case '1' || 'male':
        return 'male';
      case '2' || 'female':
        return 'female';
    }
    return null;
  }

  /// Voice names are the only signal Android gives us. Google's Bangla
  /// voice and the common bn-BD system voices are female, so a Bangla match is
  /// treated as feminine unless the name says otherwise.
  static bool _isFeminine(Map<String, String> voice) {
    final name = (voice['name'] ?? '').toLowerCase();
    if (name.contains('female') || name.contains('woman')) return true;
    if (name.contains('male') && !name.contains('female')) return false;
    return (voice['locale'] ?? '').startsWith('bn');
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {
      // Nothing playing.
    }
  }
}

/// One speaker for the whole app.
///
/// Server synthesis is the primary voice, because a phone without a Bangla voice
/// reads Bangla text in English; the device voice is the fallback for when the
/// server has no TTS key or the network is down.
///
/// Deliberately not auto-disposed: the voice sheet is dismissed as soon as a
/// command is understood, and the spoken confirmation would be cut off if the
/// speaker died with the widget that started it.
final speakerProvider = Provider<Speaker>((ref) {
  return FallbackSpeaker(
    primary: ServerTtsSpeaker(
      client: ref.watch(apiClientProvider),
      // Read through the notifier rather than watching the settings: watching
      // would rebuild the provider and cut off whatever is being spoken the
      // moment a setting changed.
      voiceGender: () => ref.read(settingsProvider).voiceGender,
    ),
    fallback: TtsSpeaker(voiceGender: () => ref.read(settingsProvider).voiceGender),
  );
});

/// The no-op speaker used in tests and on platforms with no TTS at all.
class SilentSpeaker implements Speaker {
  const SilentSpeaker();

  @override
  bool get isAvailable => false;

  @override
  Future<bool> speak(String text, {required String languageCode}) async => false;

  @override
  Future<void> stop() async {}
}
