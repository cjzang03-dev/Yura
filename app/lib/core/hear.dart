// "Clear hearing": records Hiro's voice with the phone's noise suppression,
// echo cancelling and auto gain switched on, stops by itself when he stops
// talking, and hands the sound to Yura's Gemini brain, which understands
// accents, mixed Dzongkha-English and noisy rooms far better than the
// phone's built-in speech recognition.
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:record/record.dart';
import 'name_ear.dart' show VoiceLevel;
import 'real_voice.dart' show pcmToWav;

class SmartEar {
  final _rec = AudioRecorder();
  bool recording = false;
  /// How much louder his voice was than the place, last time (for the voice check).
  double lastClearDb = 20;
  Completer<void>? _done;
  double level = 0; // 0..1, for the listening glow

  /// The room's own sound (voice range) above this is a loud place: strong
  /// wind, a bus, a market, loud music.
  static const noisyRoom = -38.0;

  Future<bool> available() async {
    try {
      return await _rec.hasPermission();
    } catch (_) {
      return false;
    }
  }

  /// Records until Hiro stops talking. Returns WAV bytes, or null if he said nothing.
  /// True when he talked again after the last [onPause] (so its early guess is old).
  bool spokeSincePause = false;

  /// [onNoisy]: called once when the place turns out to be loud (wind, a bus, a market).
  /// [onPause]: he paused (maybe done): what he said so far, so the ears can
  /// start writing it down while she waits to be sure (faster answers).
  Future<Uint8List?> listen({void Function(double level)? onLevel, void Function()? onNoisy, void Function(Uint8List wav)? onPause}) async {
    if (recording) return null;
    final Stream<Uint8List> stream;
    try {
      stream = await _rec.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
          noiseSuppress: true, // the phone's own noise remover
          echoCancel: true,
          autoGain: true,
          // Bluetooth earphones on: their mic (close to his mouth) while she listens.
          androidConfig: AndroidRecordConfig(audioSource: AndroidAudioSource.voiceRecognition, manageBluetooth: true),
        ),
      );
    } catch (_) {
      return null;
    }
    recording = true;
    _done = Completer<void>();
    final started = DateTime.now();
    final all = BytesBuilder(copy: false);
    final chunk = BytesBuilder(copy: true);
    final voiceLevel = VoiceLevel(); // wind and rumble don't count as talking
    DateTime? spokeAt, quietSince;
    var loudest = -60.0;
    var floor = -50.0; // the room's own noise (fans, wind, reels in the background…)
    var samples = 0;
    var peak = -60.0; // loudest sound at all (even if it never counted as talking)
    final recent = <double>[]; // the last second of loudness
    var paused = false;
    spokeSincePause = false;

    void step(double db) {
      level = ((db + 55) / 45).clamp(0.0, 1.0);
      onLevel?.call(level);
      final now = DateTime.now();
      samples++;
      if (db > peak) peak = db;
      recent.add(db);
      if (recent.length > 10) recent.removeAt(0);
      // Learn how loud the room is when nobody talks: the quietest of the first
      // moments (so talking straight away doesn't count as "the room"), and quiet gaps.
      if (spokeAt == null && samples <= 4) floor = samples == 1 ? db : min(floor, db);
      if (spokeAt == null && db < floor) floor = db;
      // A loud place even in the quietest moments: tell him how to help her.
      if (samples == 5 && floor > noisyRoom) onNoisy?.call();
      // Wind gusts and a noisy street slowly become "the room" too.
      if (spokeAt == null && samples > 4) floor = floor * 0.97 + db * 0.03;
      // "Talking" = clearly louder than the room, or close to his loudest so far.
      // (Low enough for his voice from across the room in a quiet place.)
      final start = max(-48.0, min(-32.0, floor + 7));
      if (db > start || (spokeAt != null && db > max(loudest - 17, floor + 5))) {
        spokeAt ??= now;
        if (db > loudest) loudest = db;
        quietSince = null;
        if (paused) {
          paused = false;
          spokeSincePause = true; // he went on: the early guess is out of date
        }
      } else if (spokeAt != null) {
        quietSince ??= now;
        if (!paused && onPause != null && now.difference(quietSince!) > const Duration(milliseconds: 400)) {
          paused = true;
          spokeSincePause = false;
          onPause(pcmToWav(all.toBytes(), rate: 16000));
        }
      }
      final silentTooLong = spokeAt == null && now.difference(started) > const Duration(seconds: 8);
      // He stopped: a pause long enough that a breath mid-sentence doesn't cut
      // him off (a bit longer after a long sentence).
      final pause = now.difference(spokeAt ?? now) > const Duration(seconds: 4) ? 1200 : 1000;
      // Or the sound went flat: the phone's auto-volume turns a fan or TV up
      // when he stops, so the room can stay "loud", but speech never stays this even.
      final flat = spokeAt != null &&
          now.difference(spokeAt!) > const Duration(milliseconds: 1500) &&
          recent.length == 10 &&
          recent.reduce(max) - recent.reduce(min) < 6;
      final finished = spokeAt != null && (flat || (quietSince != null && now.difference(quietSince!) > Duration(milliseconds: pause)));
      // Talking that never stops (strong wind): stop after a while and let the ears decide.
      final tooLong = now.difference(started) > const Duration(seconds: 20) || (spokeAt != null && now.difference(spokeAt!) > const Duration(seconds: 12));
      if ((silentTooLong || finished || tooLong) && !(_done?.isCompleted ?? true)) _done!.complete();
    }

    const chunkBytes = 3200; // 100 ms
    final sub = stream.listen((pcm) {
      all.add(pcm);
      chunk.add(pcm);
      while (chunk.length >= chunkBytes) {
        final b = chunk.takeBytes();
        step(voiceLevel.db(Uint8List.sublistView(b, 0, chunkBytes)));
        if (b.length > chunkBytes) chunk.add(Uint8List.sublistView(b, chunkBytes));
      }
    }, onDone: () {
      if (!(_done?.isCompleted ?? true)) _done!.complete();
    });
    await _done!.future;
    await sub.cancel();
    recording = false;
    level = 0;
    try {
      await _rec.stop();
    } catch (_) {}
    lastClearDb = (spokeAt == null ? peak : loudest) - floor;
    // Nothing counted as talking, but something clearly louder than the room
    // was there (a soft voice): let the ears decide instead of dropping it.
    if (spokeAt == null && peak < floor + 6) return null;
    final pcm = all.takeBytes();
    return pcm.length > 8000 ? pcmToWav(pcm, rate: 16000) : null; // less than ~0.25 s: nothing said
  }

  /// Stop early (Hiro tapped the mic again).
  void finish() {
    if (_done != null && !_done!.isCompleted) _done!.complete();
  }
}
