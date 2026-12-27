// "Hey Yura" without beeps: the microphone stays open quietly, and each short
// thing Hiro says (a pause before and after, a few seconds long) is checked
// for her name by Groq's ears (Whisper). Long talking (TV, people chatting)
// is ignored, so the free limit isn't wasted.
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:record/record.dart';
import 'real_voice.dart' show pcmToWav;
import 'util.dart' show stopCall;

/// Loudness of the voice part of the sound only: a gentle filter takes out
/// the deep rumble below about 300 Hz (wind, traffic, a fan's hum), which
/// would otherwise sound like someone talking. One per stream (it remembers
/// the last sample, so the pieces join smoothly).
class VoiceLevel {
  static const _a = 0.894; // 300 Hz at 16 kHz
  double _px = 0, _py = 0;

  double db(Uint8List f) {
    final d = ByteData.sublistView(f);
    var sum = 0.0;
    final n = f.length ~/ 2;
    for (var k = 0; k < n; k++) {
      final x = d.getInt16(k * 2, Endian.little).toDouble();
      final y = _a * (_py + x - _px);
      _px = x;
      _py = y;
      sum += y * y;
    }
    final rms = sqrt(sum / max(1, n));
    return rms <= 1 ? -90 : 20 * log(rms / 32768) / ln10;
  }
}

/// Finds short bursts of speech in a stream of sound (16 kHz, 16-bit mono).
class BurstDetector {
  static const rate = 16000;
  static const frameMs = 50;
  static const frameBytes = rate * 2 * frameMs ~/ 1000; // 1600
  final Duration minLen, maxLen, endPause;
  BurstDetector({this.minLen = const Duration(milliseconds: 350), this.maxLen = const Duration(seconds: 5), this.endPause = const Duration(milliseconds: 650)});

  final _pending = BytesBuilder(copy: false);
  final List<Uint8List> _pre = []; // a little sound from just before he spoke
  BytesBuilder? _burst;
  int _frames = 0, _speechFrames = 0, _quietFrames = 0, _seen = 0;
  double _sum = 0; // the burst's loudness, added up (to learn music as "the room")
  bool _tooLong = false;
  double floor = -50, loudest = -60;
  final _voice = VoiceLevel();

  /// Feed sound; returns finished bursts (PCM) ready to check.
  List<Uint8List> add(Uint8List pcm) {
    _pending.add(pcm);
    final out = <Uint8List>[];
    var all = _pending.takeBytes();
    var i = 0;
    for (; i + frameBytes <= all.length; i += frameBytes) {
      final f = Uint8List.sublistView(all, i, i + frameBytes);
      final b = _frame(f);
      if (b != null) out.add(b);
    }
    if (i < all.length) _pending.add(Uint8List.fromList(all.sublist(i)));
    return out;
  }

  static double db(Uint8List f) {
    final d = ByteData.sublistView(f);
    var sum = 0.0;
    final n = f.length ~/ 2;
    for (var k = 0; k < n; k++) {
      final v = d.getInt16(k * 2, Endian.little).toDouble();
      sum += v * v;
    }
    final rms = sqrt(sum / max(1, n));
    return rms <= 1 ? -90 : 20 * log(rms / 32768) / ln10;
  }

  Uint8List? _frame(Uint8List f) {
    final level = _voice.db(f);
    _seen++;
    final talking = _burst != null;
    // Learn the room's own noise while nobody talks (slowly, so speech doesn't count).
    // Music or a TV that keeps playing slowly becomes "the room" too (about 3 s).
    if (!talking) floor = _seen < 10 ? (_seen == 1 ? level : floor * 0.7 + level * 0.3) : (level < floor ? floor * 0.8 + level * 0.2 : floor * 0.985 + level * 0.015);
    // (Low enough to hear "Yura" from across a quiet room.)
    final start = max(-48.0, min(-30.0, floor + 8));
    final loud = talking ? level > max(floor + 6, loudest - 20) : level > start;
    if (!talking) {
      _pre.add(f);
      if (_pre.length > 6) _pre.removeAt(0); // 300 ms before he spoke
      if (loud) {
        _burst = BytesBuilder(copy: true);
        for (final p in _pre) {
          _burst!.add(p);
        }
        _pre.clear();
        _frames = 1;
        _speechFrames = 1;
        _quietFrames = 0;
        _tooLong = false;
        _sum = level;
        loudest = level;
      }
      return null;
    }
    _burst!.add(f);
    _frames++;
    _sum += level;
    if (loud) {
      _speechFrames++;
      _quietFrames = 0;
      if (level > loudest) loudest = level;
    } else {
      _quietFrames++;
    }
    if (_frames * frameMs > maxLen.inMilliseconds) {
      // Sound that never stops (a song, the TV): not for her. Let it go at once
      // and treat it as the room's noise, so Hiro's voice over it still stands out.
      floor = max(floor, _sum / _frames - 2);
      _burst = null;
      _tooLong = false;
      return null;
    }
    if (_quietFrames * frameMs >= endPause.inMilliseconds) {
      final b = _burst!.takeBytes();
      final spoke = _speechFrames * frameMs;
      _burst = null;
      if (_tooLong || spoke < minLen.inMilliseconds) return null;
      return b;
    }
    return null;
  }

  void reset() {
    _pending.clear();
    _pre.clear();
    _burst = null;
  }
}

/// Listens for her name. [check] gets a short WAV and says what was said (or
/// null when it couldn't check). [found] gets what he said when it has her name.
class NameEar {
  final Future<String?> Function(Uint8List wav) check;
  final bool Function(String said) hasName;
  final void Function(String said) found;
  final bool Function() busy;
  /// She's talking (not listening): only "Yura, stop" counts then.
  final bool Function()? talking;
  final Future<void> Function()? onStop;
  /// "Only answer my voice": true when the sound is clearly someone else
  /// ([clearDb]: how much louder than the place it was).
  final Future<bool> Function(Uint8List pcm, double clearDb)? notHim;
  /// Right after they talked: he can talk without her name ([isHim]: and it's his voice).
  final bool Function()? openTalk;
  final Future<bool> Function(Uint8List pcm)? isHim;
  /// Someone else called her by name: she turns them away (her words).
  final void Function(String said)? onStranger;
  NameEar({required this.check, required this.hasName, required this.found, required this.busy, this.talking, this.onStop, this.notHim, this.openTalk, this.isHim, this.onStranger});
  DateTime _lastStranger = DateTime(2000);

  /// Someone else (or the TV): checked on the phone first, so their words
  /// never go to the ears and use up the free limit.
  Future<bool> _someoneElse(Uint8List pcm) async {
    final gate = notHim;
    if (gate == null) return false;
    try {
      return await gate(pcm, _bursts.loudest - _bursts.floor);
    } catch (_) {
      return false; // can't tell: never shut him out
    }
  }

  /// Without her name she answers only a voice close to the phone (clearly
  /// louder than the room), not the TV or people talking across the room.
  bool _close() => _bursts.loudest - _bursts.floor >= 11;

  AudioRecorder? _rec;
  StreamSubscription<Uint8List>? _sub;
  // She decides he's done after a short pause, but long enough that
  // "Yura, … open YouTube" with a little pause after her name stays one piece.
  final _bursts = BurstDetector(endPause: const Duration(milliseconds: 650), maxLen: const Duration(seconds: 7));
  Uint8List? _next; // a sound that came while another was being checked
  bool running = false, _checking = false;
  DateTime _lastCheck = DateTime(2000);
  final List<DateTime> _misses = [];
  String problem = '';
  int checks = 0;
  DateTime lastSound = DateTime.now(); // the mic is still sending sound

  Future<bool> start() async {
    if (running) return true;
    try {
      final rec = _rec ??= AudioRecorder();
      if (!await rec.hasPermission()) {
        problem = 'microphone not allowed';
        return false;
      }
      final stream = await rec.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: BurstDetector.rate,
        numChannels: 1,
        noiseSuppress: true,
        autoGain: true,
        echoCancel: true,
        // Always on, so the phone's own mic: Bluetooth earphones would stay in
        // "phone call" sound all the time and his music would sound bad.
        androidConfig: AndroidRecordConfig(audioSource: AndroidAudioSource.voiceRecognition, manageBluetooth: false),
      ));
      _bursts.reset();
      lastSound = DateTime.now();
      _sub = stream.listen(_onSound, onError: (e) => problem = '$e', onDone: () => running = false);
      running = true;
      problem = '';
      return true;
    } catch (e) {
      problem = '$e';
      return false;
    }
  }

  Future<void> stop() async {
    running = false;
    await _sub?.cancel();
    _sub = null;
    try {
      await _rec?.stop();
    } catch (_) {}
  }

  /// For tests: sound as if from the microphone.
  void hearForTest(Uint8List pcm) => _onSound(pcm);

  bool _wasBusy = false;
  double _floorBefore = -50;

  void _onSound(Uint8List pcm) {
    lastSound = DateTime.now();
    final nowBusy = busy();
    if (nowBusy && !_wasBusy) _floorBefore = _bursts.floor; // the room before she talked
    if (!nowBusy && _wasBusy) afterBusy();
    _wasBusy = nowBusy;
    final bursts = _bursts.add(pcm);
    if (nowBusy) {
      // While she talks he can still cut in with "Yura, stop" (her own
      // words never count for anything else).
      if (onStop != null && (talking?.call() ?? false)) {
        for (final b in bursts) {
          unawaited(_checkStop(b));
        }
      }
      return;
    }
    for (final b in bursts) {
      unawaited(_check(b));
    }
  }

  /// She stopped talking (or listening): her own voice was heard as "the
  /// room", which would make her deaf to him for a while. Back to how quiet
  /// the room really was, and nothing of her voice is left over.
  void afterBusy() {
    _bursts.reset();
    _bursts.floor = min(_bursts.floor, _floorBefore);
    _bursts.loudest = _bursts.floor;
  }

  Future<void> _checkStop(Uint8List pcm) async {
    if (_checking) return; // one at a time (her own voice makes many sounds)
    _checking = true;
    try {
      if (await _someoneElse(pcm)) return; // her own voice, or someone else
      final said = await check(pcmToWav(pcm, rate: BurstDetector.rate));
      if (said != null && stopCall(said) && (talking?.call() ?? false)) await onStop!();
    } finally {
      _checking = false;
    }
  }

  Future<void> _check(Uint8List pcm) async {
    final now = DateTime.now();
    // Still checking the sound before? Keep this one and check it right after
    // (it may be "Hey Yura" right after someone else talked): never dropped.
    if (_checking) {
      _next = pcm;
      return;
    }
    // A very noisy room makes many short sounds: check less often then.
    _misses.removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
    if (_misses.length >= 6 && now.difference(_lastCheck) < const Duration(seconds: 4)) return;
    _checking = true;
    _lastCheck = now;
    try {
      if (await _someoneElse(pcm)) {
        _misses.add(DateTime.now());
        // Not him. Did they call her? Then she answers them herself (no
        // orders taken). Checked only now and then, so chatter nearby
        // doesn't use up the ears.
        final turnAway = onStranger;
        if (turnAway != null && !busy() && now.difference(_lastStranger) > const Duration(seconds: 8)) {
          _lastStranger = now;
          final said = await check(pcmToWav(pcm, rate: BurstDetector.rate));
          if (said != null && hasName(said) && !busy()) turnAway(said);
        }
        return;
      }
      checks++;
      final said = await check(pcmToWav(pcm, rate: BurstDetector.rate));
      if (said != null && hasName(said) && !busy()) {
        found(said);
      } else if (said != null && !busy() && (openTalk?.call() ?? false) && talkedToHer(said) && _close() && (isHim == null || await isHim!(pcm))) {
        found(said); // still talking with her: no name needed
      } else if (said != null) {
        _misses.add(DateTime.now());
      }
    } finally {
      _checking = false;
      final next = _next;
      _next = null;
      if (next != null && running && !busy()) unawaited(_check(next));
    }
  }
}

/// Without her name, is this something said to her? Not a lone "hmm" or "okay".
bool talkedToHer(String said) {
  final words = said.toLowerCase().replaceAll(RegExp(r"[^\p{L}\p{M}' ]", unicode: true), ' ').split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.length < 2) return false;
  const filler = {'hmm', 'hm', 'um', 'uh', 'ah', 'oh', 'okay', 'ok', 'yeah', 'yes', 'no', 'mm', 'huh', 'wow', 'haha', 'ha'};
  return words.any((w) => !filler.contains(w));
}
