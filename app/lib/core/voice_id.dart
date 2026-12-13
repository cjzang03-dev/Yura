// Knows Hiro's voice: a small speaker model (CAM++, via sherpa-onnx) turns a
// clip into a voiceprint, on the phone (offline, nothing leaves it). His own
// voiceprint is kept in the phone's secure vault, never in backups.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as so;
import 'voice_match.dart';

class VoiceId {
  static const _vault = FlutterSecureStorage();
  static const _key = 'hiro_voiceprint';
  so.SpeakerEmbeddingExtractor? _x;
  bool _broken = false;
  String problem = '';

  /// His voiceprint ([] until she has learned it).
  List<double> saved = const [];
  bool get learned => saved.isNotEmpty;

  Future<void> load() async {
    try {
      final raw = await _vault.read(key: _key);
      if (raw != null) saved = (jsonDecode(raw) as List).map((v) => (v as num).toDouble()).toList();
    } catch (_) {}
  }

  Future<void> save(List<double> p) async {
    saved = p;
    await _vault.write(key: _key, value: jsonEncode(p));
  }

  Future<void> forget() async {
    saved = const [];
    await _vault.delete(key: _key);
  }

  /// The speaker model, ready (copied out of the app the first time).
  Future<bool> ready() async {
    if (_x != null) return true;
    if (_broken) return false;
    try {
      so.initBindings();
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}/speaker.onnx');
      if (!await f.exists() || await f.length() < 1000000) {
        final data = await rootBundle.load('assets/models/speaker.onnx');
        await f.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
      }
      _x = so.SpeakerEmbeddingExtractor(config: so.SpeakerEmbeddingExtractorConfig(model: f.path, numThreads: 2));
      return true;
    } catch (e) {
      _broken = true;
      problem = '$e';
      return false;
    }
  }

  /// A clip's voiceprint (16 kHz, 16-bit), or null if it couldn't.
  Future<List<double>?> printOf(Uint8List pcm, {bool wav = false}) async {
    if (!await ready()) return null;
    final x = _x!;
    final samples = pcmToSamples(pcm, wav: wav);
    if (samples.length < 8000) return null; // under half a second
    final s = x.createStream();
    try {
      s.acceptWaveform(samples: samples, sampleRate: 16000);
      s.inputFinished();
      if (!x.isReady(s)) return null;
      return x.compute(s).toList();
    } finally {
      s.free();
    }
  }

  /// How much this clip sounds like Hiro (null: can't tell).
  Future<double?> likeness(Uint8List pcm) async {
    if (!learned) return null;
    final p = await printOf(pcm);
    return p == null ? null : voiceLikeness(p, saved);
  }
}
