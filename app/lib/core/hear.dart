// "Clear hearing": records Hiro's voice with the phone's noise suppression,
// echo cancelling and auto gain switched on, stops by itself when he stops
// talking, and hands the sound to Yura's Gemini brain, which understands
// accents, mixed Dzongkha-English and noisy rooms far better than the
// phone's built-in speech recognition.
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class SmartEar {
  final _rec = AudioRecorder();
  bool recording = false;
  Completer<void>? _done;
  double level = 0; // 0..1, for the listening glow

  Future<bool> available() async {
    try {
      return await _rec.hasPermission();
    } catch (_) {
      return false;
    }
  }

  /// Records until Hiro stops talking. Returns WAV bytes, or null if he said nothing.
  Future<Uint8List?> listen({void Function(double level)? onLevel}) async {
    if (recording) return null;
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/yura_hear.wav';
    try {
      await _rec.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
          noiseSuppress: true, // the phone's own noise remover
          echoCancel: true,
          autoGain: true,
          androidConfig: AndroidRecordConfig(audioSource: AndroidAudioSource.voiceRecognition),
        ),
        path: path,
      );
    } catch (_) {
      return null;
    }
    recording = true;
    _done = Completer<void>();
    final started = DateTime.now();
    DateTime? spokeAt, quietSince;
    var loudest = -60.0;
    var floor = -50.0; // the room's own noise (fans, reels in the background…)
    var samples = 0;
    final sub = _rec.onAmplitudeChanged(const Duration(milliseconds: 100)).listen((a) {
      final db = a.current.isFinite ? a.current : -60.0;
      level = ((db + 55) / 45).clamp(0.0, 1.0);
      onLevel?.call(level);
      final now = DateTime.now();
      // Learn how loud the room is when nobody talks (first moments, and quiet gaps).
      samples++;
      if (spokeAt == null && samples <= 4) floor = samples == 1 ? db : (floor * 0.6 + db * 0.4);
      if (spokeAt == null && db < floor) floor = db;
      // "Talking" = clearly louder than the room, or close to his loudest so far.
      final start = max(-42.0, min(-30.0, floor + 9));
      if (db > start || (spokeAt != null && db > max(loudest - 17, floor + 5))) {
        spokeAt ??= now;
        if (db > loudest) loudest = db;
        quietSince = null;
      } else if (spokeAt != null) {
        quietSince ??= now;
      }
      final silentTooLong = spokeAt == null && now.difference(started) > const Duration(seconds: 8);
      // He stopped: a short pause after a short command, a bit longer after a long sentence.
      final pause = now.difference(spokeAt ?? now) > const Duration(seconds: 4) ? 1300 : 1000;
      final finished = spokeAt != null && quietSince != null && now.difference(quietSince!) > Duration(milliseconds: pause);
      final tooLong = now.difference(started) > const Duration(seconds: 30);
      if ((silentTooLong || finished || tooLong) && !(_done?.isCompleted ?? true)) _done!.complete();
    });
    await _done!.future;
    await sub.cancel();
    recording = false;
    level = 0;
    final out = await _rec.stop();
    if (spokeAt == null || out == null) return null;
    try {
      final bytes = await File(out).readAsBytes();
      return bytes.length > 8000 ? bytes : null; // less than ~0.25 s: nothing said
    } catch (_) {
      return null;
    }
  }

  /// Stop early (Hiro tapped the mic again).
  void finish() {
    if (_done != null && !_done!.isCompleted) _done!.complete();
  }
}
