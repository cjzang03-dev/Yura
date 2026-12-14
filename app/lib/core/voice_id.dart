// Knows Hiro's voice: a small speaker model (TitaNet, via sherpa-onnx) turns a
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
  /// Which speaker model made the saved voiceprint (a print from another model doesn't fit).
  static const model = 'titanet-s';
  so.SpeakerEmbeddingExtractor? _x;
  bool _broken = false;
  String problem = '';

  /// His voiceprint ([] until she has learned it).
  List<double> saved = const [];
  bool get learned => saved.isNotEmpty;

  /// She knew his voice with her old ears: he has to read the lines once more.
  bool relearn = false;

  Future<void> load() async {
    try {
      final raw = await _vault.read(key: _key);
      if (raw == null) return;
      final j = jsonDecode(raw);
      if (j is Map && j['model'] == model) {
        saved = (j['print'] as List).map((v) => (v as num).toDouble()).toList();
      } else {
        relearn = true; // an older voiceprint
      }
    } catch (_) {}
  }

  String _encode(List<double> p) => jsonEncode({'model': model, 'print': p});

  Future<void> save(List<double> p) async {
    saved = p;
    relearn = false;
    await _vault.write(key: _key, value: _encode(p));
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
      final f = File('${dir.path}/speaker-$model.onnx');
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
  Future<List<double>?> printOf(Uint8List pcm, {bool wav = false}) => _printOf(pcmToSamples(pcm, wav: wav));

  Future<List<double>?> _printOf(Float32List samples) async {
    if (!await ready()) return null;
    final x = _x!;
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

  /// The last few checks (shown in Settings): how alike, and what she decided.
  final List<({double score, VoiceVerdict verdict})> recent = [];
  int _learnedSince = 0;

  /// When she last heard surely him: his voice is his key for a little while
  /// (no PIN needed for everyday things then).
  DateTime lastHim = DateTime(2000);
  ({Float32List samples, DateTime at})? _unsure; // the last clip she wasn't sure about
  bool get heardHimLately => learned && DateTime.now().difference(lastHim) < const Duration(minutes: 3);

  /// Is this Hiro? true / false, or null when she can't tell (too short, or
  /// the checker isn't working: then she doesn't block anyone).
  Future<bool?> isHim(Uint8List pcm, {bool wav = false, required double clearDb}) async {
    final v = await check(pcm, wav: wav, clearDb: clearDb);
    return v == null ? null : v == VoiceVerdict.him;
  }

  /// Him, not sure, or someone else; null when she can't tell at all.
  Future<VoiceVerdict?> check(Uint8List pcm, {bool wav = false, required double clearDb}) async {
    if (!learned) return null;
    final samples = pcmToSamples(pcm, wav: wav);
    final p = await _printOf(samples);
    if (p == null) return null;
    var score = voiceLikeness(p, saved);
    var verdict = voiceVerdict(score, clearDb: clearDb);
    // Not sure, and she wasn't sure a moment ago either (he said it again):
    // both together are more of his voice, so she can tell better.
    final before = _unsure;
    _unsure = null;
    if (verdict != VoiceVerdict.him && before != null && DateTime.now().difference(before.at) < const Duration(seconds: 25)) {
      final both = await _printOf(Float32List.fromList([...before.samples, ...samples]));
      if (both != null) {
        final s2 = voiceLikeness(both, saved);
        if (s2 > score) {
          score = s2;
          verdict = voiceVerdict(s2, clearDb: clearDb);
        }
      }
    }
    if (verdict == VoiceVerdict.unsure) _unsure = (samples: samples, at: DateTime.now());
    recent.add((score: score, verdict: verdict));
    if (verdict == VoiceVerdict.him) lastHim = DateTime.now();
    if (recent.length > 6) recent.removeAt(0);
    // Surely him: learn a little from it (saved now and then).
    if (goodToLearn(score) && clearDb >= 12) {
      saved = nudgePrint(saved, p);
      if (++_learnedSince >= 5) {
        _learnedSince = 0;
        try {
          await _vault.write(key: _key, value: _encode(saved));
        } catch (_) {}
      }
    }
    return verdict;
  }
}
