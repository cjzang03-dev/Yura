// "Clear hearing": records Hiro's voice with the phone's noise suppression,
// echo cancelling and auto gain switched on, stops by itself when he stops
// talking, and hands the sound to Yura's Gemini brain, which understands
// accents, mixed Dzongkha-English and noisy rooms far better than the
// phone's built-in speech recognition.
import 'dart:async';
import 'dart:io';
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
    final sub = _rec.onAmplitudeChanged(const Duration(milliseconds: 120)).listen((a) {
      final db = a.current.isFinite ? a.current : -60.0;
      level = ((db + 55) / 45).clamp(0.0, 1.0);
      onLevel?.call(level);
      final now = DateTime.now();
      // "Talking" = clearly louder than the quietest the room has been.
      if (db > -38 || (spokeAt != null && db > loudest - 18)) {
        spokeAt ??= now;
        if (db > loudest) loudest = db;
        quietSince = null;
      } else if (spokeAt != null) {
        quietSince ??= now;
      }
      final silentTooLong = spokeAt == null && now.difference(started) > const Duration(seconds: 7);
      final finished = spokeAt != null && quietSince != null && now.difference(quietSince!) > const Duration(milliseconds: 1500);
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
