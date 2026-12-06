import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';

import '../../data/remote/api_client.dart';
import '../../data/repositories/auth_repository.dart' show ApiException;
import 'speaker.dart';

/// Speaks using audio synthesised by our own server.
///
/// Many Android phones sold in Bangladesh have no Bangla voice installed, so
/// device TTS reads Bangla text with an English voice. Synthesising on the
/// server (`POST /ai/tts`, Gemini TTS) gives every phone the same voice instead
/// of depending on what the phone shipped with.
///
/// This is best-effort like every other speaker: if the server has no TTS key or
/// the network drops, [isAvailable] turns false and [FallbackSpeaker] hands the
/// same text to the device voice.
class ServerTtsSpeaker implements Speaker {
  ServerTtsSpeaker({
    required ApiClient client,
    required String Function() voiceGender,
    AudioPlayer? player,
  })  : _client = client,
        _voiceGender = voiceGender,
        _player = player;

  /// One request is capped server-side; longer answers are split on sentence
  /// boundaries so a full treatment is still read end to end.
  ///
  /// 500 rather than 1700 because the server voice answers with WAV: at 48 KB/s
  /// a 1700-character chunk is a 6 MB response that must arrive before the first
  /// syllable is heard. Shorter chunks start playing sooner and retry cheaper.
  static const int _chunkChars = 500;

  final ApiClient _client;

  /// Read on every request rather than captured once: the speaker lives for the
  /// whole session, so a value copied at construction would keep speaking in the
  /// old voice until the app restarted.
  final String Function() _voiceGender;

  /// One player for the whole session, deliberately. Creating one per clip leaks
  /// an audio element on the web and adds a platform round trip before the first
  /// syllable.
  AudioPlayer? _player;

  /// The in-flight construction. Without it two overlapping `speak()` calls both
  /// see `_player == null` while the first awaits `setReleaseMode`, and each
  /// builds a player — the loser's element is then orphaned.
  Future<AudioPlayer>? _playerBuild;

  /// Bumped by every `speak()` and by [stop]. A superseded reading compares it
  /// and gives up instead of carrying on with its next chunk.
  int _generation = 0;

  /// The clip currently being spoken, completed by [stop] as well as by the end
  /// of the audio.
  Completer<void>? _playing;

  /// Set by [stop] so a multi-sentence answer does not start its next chunk
  /// after the farmer has asked it to be quiet.
  bool _cancelled = false;

  bool _available = true;

  @override
  bool get isAvailable => _available;

  /// Returns a player configured to survive the end of a clip.
  ///
  /// The default `ReleaseMode.release` tears the audio element down when
  /// playback finishes; the next `play()` on that player then silently does
  /// nothing until the page is reloaded (bluefireteam/audioplayers#1696). Read
  /// aloud is tapped repeatedly in one session, so the player must outlive a
  /// clip, which is exactly what `ReleaseMode.stop` keeps it for.
  Future<AudioPlayer> _ensurePlayer() {
    final existing = _player;
    if (existing != null) return Future.value(existing);
    return _playerBuild ??= _createPlayer();
  }

  Future<AudioPlayer> _createPlayer() async {
    final created = AudioPlayer();
    try {
      await created.setReleaseMode(ReleaseMode.stop);
    } catch (_) {
      // Leave the default mode rather than failing the attempt outright.
    }
    _player = created;
    return created;
  }

  /// Throws the player away so the next attempt starts from a clean element.
  Future<void> _discardPlayer() async {
    final player = _player;
    _player = null;
    _playerBuild = null;
    try {
      await player?.dispose();
    } catch (_) {
      // A dead element is already unusable; nothing to report.
    }
  }

  @override
  Future<bool> speak(String text, {required String languageCode}) async {
    if (!_available || text.trim().isEmpty) return false;
    _cancelled = false;
    // A reading that starts now supersedes any earlier one. `_cancelled` alone
    // cannot express that: the new call has just cleared it, so the old loop
    // would see "not cancelled" and keep talking.
    final generation = ++_generation;

    final language = languageCode == 'en' ? 'en' : 'bn';
    for (final chunk in _chunks(text)) {
      // True, not false: a cancelled reading has done what was asked of it, and
      // reporting failure would send the same text to the device voice after the
      // farmer pressed stop.
      if (_cancelled || generation != _generation) return true;
      try {
        final response = await _client.post(
          '/ai/tts',
          // Synthesis is not an instant call: the default 25 s deadline would
          // report a slow answer as one that never arrived.
          timeout: const Duration(seconds: 60),
          body: {
            'text': chunk,
            'language': language,
            // The server falls back to the stored preference when this is
            // absent; sending it keeps a just-changed voice from waiting on the
            // profile round trip.
            'voice': _voiceGender(),
          },
        );
        final audio = response['audio_base64'];
        if (audio is! String || audio.isEmpty) {
          _available = false;
          return false;
        }

        // Stop can arrive while the request is in flight; without this check the
        // clip starts playing after the control has already gone back to idle.
        if (_cancelled || generation != _generation) return true;

        final player = await _ensurePlayer();
        await player.stop();
        if (_cancelled || generation != _generation) return true;

        // Awaiting the stream directly would keep [stop] from ending the wait,
        // so the completer is completed by either the end of the clip or the
        // farmer tapping stop.
        final done = Completer<void>();
        _playing = done;
        final subscription = player.onPlayerComplete.listen(
          (_) {
            if (!done.isCompleted) done.complete();
          },
          // A media error after `play()` returns never reaches the catch below
          // on its own: without this the wait never ends and the control stays
          // in its "speaking" state until something else completes it.
          onError: (Object error) {
            if (!done.isCompleted) done.completeError(error);
          },
        );
        try {
          await player.play(
            BytesSource(
              base64Decode(audio),
              mimeType: response['mime_type'] as String? ?? 'audio/mpeg',
            ),
          );
          // Finish this sentence before requesting the next one, so the answer
          // is not spoken over itself.
          await done.future;
        } finally {
          await subscription.cancel();
          if (!done.isCompleted) done.complete();
          if (identical(_playing, done)) _playing = null;
        }
      } on ApiException catch (error) {
        // 503 means the server has no TTS key: that will not fix itself this
        // session, so stop trying and let the device voice take over. A 4xx on
        // one chunk is about that text only and must not disable the feature.
        if (error.statusCode == 503 || error.code == 'network_error') {
          _available = false;
        }
        return false;
      } catch (_) {
        // A playback failure is about this attempt, not about the session: drop
        // the player so the next tap starts from a clean one. Marking the
        // speaker unavailable here is what made the button silently dead until
        // the page was reloaded.
        await _discardPlayer();
        return false;
      }
    }
    return true;
  }

  @override
  Future<void> stop() async {
    _cancelled = true;
    _generation += 1;
    final playing = _playing;
    if (playing != null && !playing.isCompleted) playing.complete();
    try {
      await _player?.stop();
    } catch (_) {
      // Nothing playing.
    }
  }

  /// Splits on Bangla/English sentence ends, never inside a sentence.
  ///
  /// A period *between two digits* is a decimal point, so `২.৫` stays whole;
  /// a period anywhere else ends the sentence, including one that follows a
  /// number. Periods were missing from the separator set entirely, which made a
  /// period-separated answer one enormous "sentence".
  static List<String> _chunks(String text) {
    final sentences = _sentences(text)
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty);

    final chunks = <String>[];
    var buffer = '';
    for (final sentence in sentences) {
      for (final piece in _splitLong(sentence)) {
        if (buffer.isEmpty) {
          buffer = piece;
        } else if (buffer.length + piece.length + 2 <= _chunkChars) {
          // A space, not a Bangla full stop: `_sentences` keeps each sentence's
          // own terminator, so adding one here produced "…soil.। Water…".
          buffer = '$buffer $piece';
        } else {
          chunks.add(buffer);
          buffer = piece;
        }
      }
    }
    if (buffer.isNotEmpty) chunks.add(buffer);
    return chunks.isEmpty ? <String>[text.trim()] : chunks;
  }

  /// Splits on sentence ends, keeping a decimal point inside its number.
  ///
  /// `\d` matches only ASCII digits, and these answers are in Bengali, so the
  /// digit test spells both out. A period is a separator unless a digit sits on
  /// each side of it — one on each side, not merely before it, or a sentence
  /// that ends in a number would never end.
  static List<String> _sentences(String text) {
    final out = <String>[];
    final chars = text.split('');
    var current = '';
    for (var i = 0; i < chars.length; i += 1) {
      final char = chars[i];
      current += char;
      if (char == '.') {
        final before = i > 0 ? chars[i - 1] : '';
        final after = i + 1 < chars.length ? chars[i + 1] : '';
        if (_isDigit(before) && _isDigit(after)) continue;
      }
      if (char == '।' || char == '.' || char == '!' || char == '?' || char == '\n') {
        out.add(current);
        current = '';
      }
    }
    if (current.trim().isNotEmpty) out.add(current);
    return out;
  }

  static bool _isDigit(String char) {
    if (char.isEmpty) return false;
    final code = char.codeUnitAt(0);
    return (code >= 0x30 && code <= 0x39) || (code >= 0x09E6 && code <= 0x09EF);
  }

  /// A sentence longer than a chunk is broken on spaces, not cut.
  ///
  /// The old code took `substring(0, _chunkChars)` and dropped the rest, so an
  /// answer that used periods as sentence ends lost everything after the first
  /// five hundred characters. Only a single word longer than the limit is cut.
  static List<String> _splitLong(String sentence) {
    if (sentence.length <= _chunkChars) return <String>[sentence];

    final pieces = <String>[];
    var buffer = '';
    for (final word in sentence.split(' ')) {
      if (word.length > _chunkChars) {
        if (buffer.isNotEmpty) {
          pieces.add(buffer);
          buffer = '';
        }
        for (var i = 0; i < word.length; i += _chunkChars) {
          final end = i + _chunkChars < word.length ? i + _chunkChars : word.length;
          pieces.add(word.substring(i, end));
        }
        continue;
      }
      if (buffer.isEmpty) {
        buffer = word;
      } else if (buffer.length + 1 + word.length <= _chunkChars) {
        buffer = '$buffer $word';
      } else {
        pieces.add(buffer);
        buffer = word;
      }
    }
    if (buffer.isNotEmpty) pieces.add(buffer);
    return pieces.isEmpty ? <String>[sentence] : pieces;
  }
}

/// Uses the server voice when it works and the device voice when it does not.
///
/// `isAvailable` is true when *either* can speak, so the read-aloud control only
/// disappears when there is genuinely no way to hear the answer.
class FallbackSpeaker implements Speaker {
  FallbackSpeaker({required this.primary, required this.fallback});

  final Speaker primary;
  final Speaker fallback;

  @override
  bool get isAvailable => primary.isAvailable || fallback.isAvailable;

  @override
  Future<bool> speak(String text, {required String languageCode}) async {
    if (primary.isAvailable) {
      // The return value is the signal, not `isAvailable`: a playback failure is
      // reported without disabling the server voice for the session, and reading
      // only the flag is what left the phone silent with a working device voice.
      if (await primary.speak(text, languageCode: languageCode)) return true;
    }
    return fallback.speak(text, languageCode: languageCode);
  }

  @override
  Future<void> stop() async {
    await primary.stop();
    await fallback.stop();
  }
}
