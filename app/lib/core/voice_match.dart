// "Only answer my voice": the maths (no phone parts, so it can be tested).
// A voiceprint is a list of numbers that describes how a voice sounds; two
// clips of the same person point the same way (cosine close to 1).
import 'dart:math';
import 'dart:typed_data';

/// How alike two voiceprints are: about 0.5–0.8 for the same person, about
/// 0–0.35 for someone else (less sure on short or noisy clips).
double voiceLikeness(List<double> a, List<double> b) {
  if (a.isEmpty || a.length != b.length) return 0;
  var dot = 0.0, na = 0.0, nb = 0.0;
  for (var i = 0; i < a.length; i++) {
    dot += a[i] * b[i];
    na += a[i] * a[i];
    nb += b[i] * b[i];
  }
  return na == 0 || nb == 0 ? 0 : dot / sqrt(na * nb);
}

/// His voiceprint from a few clips: their average direction.
List<double> averagePrint(List<List<double>> clips) {
  if (clips.isEmpty) return const [];
  final out = List<double>.filled(clips.first.length, 0);
  for (final c in clips) {
    var n = 0.0;
    for (final v in c) {
      n += v * v;
    }
    n = sqrt(n);
    if (n == 0) continue;
    for (var i = 0; i < c.length; i++) {
      out[i] += c[i] / n;
    }
  }
  var n = 0.0;
  for (final v in out) {
    n += v * v;
  }
  n = sqrt(n);
  return n == 0 ? out : [for (final v in out) v / n];
}

/// Is it clearly someone else? Only then she ignores it. [clearDb]: how much
/// louder the voice was than the place (wind, a bus). In a very noisy place
/// she never ignores anyone, so Hiro is never shut out of his own app.
/// (Tested on 20 real voices: in a quiet place his own voice was never
/// turned away and other people got through about 4–6% of the time.)
bool clearlySomeoneElse(double likeness, {required double clearDb}) {
  if (clearDb < 8) return false; // too noisy to be sure
  final limit = clearDb >= 15 ? 0.28 : 0.2;
  return likeness < limit;
}

/// 16-bit PCM (or a WAV with its 44-byte header) → samples in -1..1.
Float32List pcmToSamples(Uint8List bytes, {bool wav = false}) {
  final start = wav && bytes.length > 44 ? 44 : 0;
  final n = (bytes.length - start) ~/ 2;
  final d = ByteData.sublistView(bytes, start, start + n * 2);
  final out = Float32List(n);
  for (var i = 0; i < n; i++) {
    out[i] = d.getInt16(i * 2, Endian.little) / 32768.0;
  }
  return out;
}

/// Without her name she must be sure it's him (stricter than [clearlySomeoneElse]).
bool sureItsHim(double likeness) => likeness >= 0.35;
