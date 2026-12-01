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
/// server (`POST /ai/tts`, Google Cloud bn-BD, female) gives every phone the same
/// voice instead of depending on what the phone shipped with.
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
  static const int _chunkChars = 1700;

  final ApiClient _client;

  /// Read on every request rather than captured once: the speaker lives for the
  /// whole session, so a value copied at construction would keep speaking in the
  /// old voice until the app restarted.
  final String Function() _voiceGender;

  /// One player for the whole session, deliberately. Creating one per clip leaks
  /// an audio element on the web and adds a platform round trip before the first
  /// syllable.
  AudioPlayer? _player;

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
  Future<AudioPlayer> _ensurePlayer() async {
    final existing = _player;
    if (existing != null) return existing;
    final created = AudioPlayer();
    await created.setReleaseMode(ReleaseMode.stop);
    _player = created;
    return created;
  }

  /// Throws the player away so the next attempt starts from a clean element.
  Future<void> _discardPlayer() async {
    final player = _player;
    _player = null;
    try {
      await player?.dispose();
    } catch (_) {
      // A dead element is already unusable; nothing to report.
    }
  }

  @override
  Future<void> speak(String text, {required String languageCode}) async {
    if (!_available || text.trim().isEmpty) return;
    _cancelled = false;

    final language = languageCode == 'en' ? 'en' : 'bn';
    for (final chunk in _chunks(text)) {
      if (_cancelled) return;
      try {
        final response = await _client.post(
          '/ai/tts',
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
          return;
        }

        final player = await _ensurePlayer();
        await player.stop();

        // Awaiting the stream directly would keep [stop] from ending the wait,
        // so the completer is completed by either the end of the clip or the
        // farmer tapping stop.
        final done = Completer<void>();
        _playing = done;
        final subscription = player.onPlayerComplete.listen((_) {
          if (!done.isCompleted) done.complete();
        });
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
        return;
      } catch (_) {
        // A playback failure is about this attempt, not about the session: drop
        // the player so the next tap starts from a clean one. Marking the
        // speaker unavailable here is what made the button silently dead until
        // the page was reloaded.
        await _discardPlayer();
        return;
      }
    }
  }

  @override
  Future<void> stop() async {
    _cancelled = true;
    final playing = _playing;
    if (playing != null && !playing.isCompleted) playing.complete();
    try {
      await _player?.stop();
    } catch (_) {
      // Nothing playing.
    }
  }

  /// Splits on Bangla/English sentence ends, never inside a sentence.
  static List<String> _chunks(String text) {
    final sentences = text
        .split(RegExp(r'[।!?\n]+'))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty);

    final chunks = <String>[];
    var buffer = '';
    for (final sentence in sentences) {
      final piece = sentence.length > _chunkChars
          ? sentence.substring(0, _chunkChars)
          : sentence;
      if (buffer.isEmpty) {
        buffer = piece;
      } else if (buffer.length + piece.length + 2 <= _chunkChars) {
        buffer = '$buffer। $piece';
      } else {
        chunks.add(buffer);
        buffer = piece;
      }
    }
    if (buffer.isNotEmpty) chunks.add(buffer);
    return chunks.isEmpty ? <String>[text.trim()] : chunks;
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
  Future<void> speak(String text, {required String languageCode}) async {
    if (primary.isAvailable) {
      await primary.speak(text, languageCode: languageCode);
      // The primary marks itself unavailable when it fails, which is the signal
      // to re-speak this same text through the fallback.
      if (primary.isAvailable) return;
    }
    await fallback.speak(text, languageCode: languageCode);
  }

  @override
  Future<void> stop() async {
    await primary.stop();
    await fallback.stop();
  }
}
