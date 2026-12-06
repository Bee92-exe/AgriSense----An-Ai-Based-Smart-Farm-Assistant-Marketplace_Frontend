import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:record/record.dart';

import '../../data/remote/api_client.dart';
import '../../data/repositories/auth_repository.dart' show ApiException;
import 'speech_recognizer.dart';

/// Speech recognition done on the server, by Gemini.
///
/// The device recogniser is trained on standard Bangla, so a farmer speaking
/// Chittagong or Sylhet dialect is often heard as a different sentence — and a
/// wrong transcript routes the wrong screen, which looks like the app is broken
/// rather than like it misheard. Gemini's audio understanding is told to keep
/// dialect spellings and farm vocabulary, so the utterance is recorded here and
/// posted to `POST /api/voice/transcribe` instead.
///
/// There are no partial results on this path: the sheet shows the level meter
/// while it records, then the transcript when it arrives. That is the trade for
/// a transcript that is actually right.
class ServerSpeechRecognizer implements SpeechRecognizer {
  ServerSpeechRecognizer({required ApiClient client, AudioRecorder? recorder})
      : _client = client,
        _recorder = recorder ?? AudioRecorder();

  /// 16 kHz mono is what Gemini needs for speech and keeps a 15-second
  /// utterance under 500 KB, which a 2G connection can still upload.
  static const int _sampleRate = 16000;

  /// How long the farmer may go quiet before the utterance is sent. Long enough
  /// for a pause between two words, short enough not to make them wait out the
  /// whole listening window.
  static const Duration _silence = Duration(milliseconds: 2500);

  /// Below this the meter shows nothing and the silence clock keeps running.
  static const double _levelFloor = 1.5;

  final ApiClient _client;
  final AudioRecorder _recorder;

  StreamSubscription<Uint8List>? _subscription;
  final BytesBuilder _pcm = BytesBuilder(copy: false);

  Timer? _deadline;
  Timer? _silenceWatch;
  DateTime _lastVoice = DateTime.now();
  DateTime _startedAt = DateTime.now();

  /// Set by [cancel]: a superseded recording must not upload or answer.
  bool _cancelled = false;

  /// Set once the session has been finished, so the deadline, the silence watch
  /// and the stream error cannot each finish it a second time.
  bool _closed = false;

  bool _listening = false;
  bool _ready = false;

  @override
  bool get isListening => _listening;

  @override
  Future<bool> prepare() async {
    if (_ready) return true;
    try {
      // Asks for the microphone the first time and returns the stored answer
      // afterwards, so the sheet does not prompt on every opening.
      _ready = await _recorder.hasPermission();
    } catch (_) {
      _ready = false;
    }
    return _ready;
  }

  @override
  Future<void> start({
    required void Function(SpeechHeard) onHeard,
    required void Function(double level) onLevel,
    required void Function() onDone,
    Duration listenFor = const Duration(seconds: 15),
  }) async {
    _cancelled = false;
    _closed = false;
    _pcm.clear();
    _startedAt = DateTime.now();
    _lastVoice = _startedAt;

    final Stream<Uint8List> stream;
    try {
      stream = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: _sampleRate,
          numChannels: 1,
          // A farmer in a field is quiet and far from the phone, and a fan or a
          // pump is not. These three are what the platform offers for that.
          autoGain: true,
          echoCancel: true,
          noiseSuppress: true,
        ),
      );
    } catch (_) {
      // No microphone, no permission, or a platform without capture: the sheet
      // goes on to offer the typed command instead of waiting.
      _ready = false;
      onDone();
      return;
    }

    _listening = true;
    _subscription = stream.listen(
      (data) {
        if (_closed || _cancelled) return;
        _pcm.add(data);
        final level = _levelOf(data);
        onLevel(level);
        if (level >= _levelFloor) _lastVoice = DateTime.now();
      },
      onError: (_) => unawaited(_finish(onHeard, onDone)),
      cancelOnError: true,
    );

    _deadline = Timer(listenFor, () => unawaited(_finish(onHeard, onDone)));
    _silenceWatch = Timer.periodic(const Duration(milliseconds: 400), (timer) {
      if (_closed) {
        timer.cancel();
        return;
      }
      // A second of grace at the start: the first frame of audio arrives after
      // the stream opens, and stopping on that gap would upload nothing.
      if (DateTime.now().difference(_startedAt) < const Duration(seconds: 1)) return;
      if (DateTime.now().difference(_lastVoice) >= _silence) {
        timer.cancel();
        unawaited(_finish(onHeard, onDone));
      }
    });
  }

  /// Stops the recorder, uploads what was captured, and reports the transcript.
  Future<void> _finish(
    void Function(SpeechHeard) onHeard,
    void Function() onDone,
  ) async {
    if (_closed) return;
    _closed = true;
    _listening = false;
    _deadline?.cancel();
    _silenceWatch?.cancel();

    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    try {
      await _recorder.stop();
    } catch (_) {
      // The stream is already closed; the bytes are what matter.
    }

    final pcm = _pcm.takeBytes();
    if (_cancelled || pcm.isEmpty) {
      onDone();
      return;
    }

    try {
      final response = await _client.multipartPost(
        '/voice/transcribe',
        fileBytes: _asWav(pcm),
        filename: 'command.wav',
        fieldName: 'audio',
        fields: const {'language': 'bn'},
        contentType: 'audio/wav',
      );
      if (_cancelled) {
        onDone();
        return;
      }
      final transcript = (response['transcript'] as String?)?.trim() ?? '';
      if (transcript.isEmpty) {
        onDone();
        return;
      }
      // Final on the first result: this path has no partials, and the controller
      // acts on a final transcript.
      onHeard(SpeechHeard(text: transcript, isFinal: true));
    } on ApiException {
      // The server said why (503 with no key, 422 with no speech). The sheet
      // shows its own wording and offers the typed command, which is the same
      // state a silent device session ends in.
    } catch (_) {
      // Same as above: nothing usable was heard.
    }
    onDone();
  }

  @override
  Future<void> cancel() async {
    _cancelled = true;
    _closed = true;
    _listening = false;
    _deadline?.cancel();
    _silenceWatch?.cancel();
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    _pcm.clear();
    try {
      await _recorder.cancel();
    } catch (_) {
      // Nothing recording is not an error.
    }
  }

  /// Wraps raw PCM in a RIFF header.
  ///
  /// `pcm16bits` is headerless by definition, and the server accepts
  /// `audio/wav`; wrapping here keeps the upload to one supported type instead of
  /// teaching the API a second one.
  Uint8List _asWav(List<int> pcm) {
    final header = ByteData(44);
    void ascii(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        header.setUint8(offset + i, value.codeUnitAt(i));
      }
    }

    ascii(0, 'RIFF');
    header.setUint32(4, 36 + pcm.length, Endian.little);
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little); // PCM
    header.setUint16(22, 1, Endian.little); // mono
    header.setUint32(24, _sampleRate, Endian.little);
    header.setUint32(28, _sampleRate * 2, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    ascii(36, 'data');
    header.setUint32(40, pcm.length, Endian.little);

    return Uint8List.fromList([...header.buffer.asUint8List(), ...pcm]);
  }

  /// Maps a PCM buffer onto the sheet's 0-10 meter.
  ///
  /// At most 512 samples are read: the meter only needs a shape, and squaring
  /// every sample of a 100 ms buffer on the UI isolate is work nobody sees.
  static double _levelOf(Uint8List data) {
    if (data.length < 4) return 0;
    final view = ByteData.sublistView(data);
    final samples = data.length ~/ 2;
    final step = samples > 512 ? samples ~/ 512 : 1;

    var sum = 0.0;
    var counted = 0;
    for (var i = 0; i + 1 < data.length && counted < 512; i += 2 * step) {
      final sample = view.getInt16(i, Endian.little) / 32768.0;
      sum += sample * sample;
      counted++;
    }
    if (counted == 0 || sum <= 0) return 0;

    final rms = math.sqrt(sum / counted);
    if (rms <= 0.0001) return 0;
    // dBFS: speech sits around -30 dB, silence below -60. Six dB per point puts
    // normal speech at 5 and a shout at 10.
    final db = 20 * (math.log(rms) / math.ln10);
    return ((db + 60) / 6).clamp(0, 10);
  }
}

/// Uses the server recogniser when the microphone can be opened, and the device
/// recogniser when it cannot.
///
/// The decision is made once in [prepare]: switching mid-session would record
/// one utterance twice, and the sheet shows a single listening state.
class FallbackSpeechRecognizer implements SpeechRecognizer {
  FallbackSpeechRecognizer({required this.primary, required this.fallback});

  final SpeechRecognizer primary;
  final SpeechRecognizer fallback;

  SpeechRecognizer? _chosen;

  @override
  bool get isListening => _chosen?.isListening ?? false;

  @override
  Future<bool> prepare() async {
    final chosen = _chosen;
    if (chosen != null) return chosen.prepare();
    try {
      if (await primary.prepare()) {
        _chosen = primary;
        return true;
      }
    } catch (_) {
      // Fall through to the device recogniser.
    }
    if (await fallback.prepare()) {
      _chosen = fallback;
      return true;
    }
    return false;
  }

  @override
  Future<void> start({
    required void Function(SpeechHeard) onHeard,
    required void Function(double level) onLevel,
    required void Function() onDone,
    Duration listenFor = const Duration(seconds: 15),
  }) async {
    final chosen = _chosen ?? (_chosen = primary);
    await chosen.start(
      onHeard: onHeard,
      onLevel: onLevel,
      onDone: onDone,
      listenFor: listenFor,
    );
  }

  @override
  Future<void> cancel() async {
    await (_chosen ?? primary).cancel();
  }
}
