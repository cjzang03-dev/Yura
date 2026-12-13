// "Only answer my voice": the maths (no phone parts, so it can be tested).
// A voiceprint is a list of numbers that describes how a voice sounds; two
// clips of the same person point the same way (cosine close to 1).
import 'dart:math';
import 'dart:typed_data';

/// How alike two voiceprints are: about 0.4–0.8 for the same person, about
/// 0–0.3 for someone else (less sure on short or noisy clips).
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

/// What she makes of a voice: him, not sure (she asks him to say it again),
/// or someone else (she turns them away).
enum VoiceVerdict { him, unsure, stranger }

/// Is it his voice? She obeys only when she's sure. [clearDb]: how much
/// louder the voice was than the place; in wind or a crowd his voice matches
/// less well, so she's a little less strict there (and asks again when torn).
/// (TitaNet, tested on 20 real voices, with and without wind: his clips
/// scored about 0.4–0.8, other people almost never above 0.33.)
VoiceVerdict voiceVerdict(double likeness, {required double clearDb}) {
  final noisy = clearDb < 12;
  if (likeness >= (noisy ? 0.35 : 0.40)) return VoiceVerdict.him;
  if (likeness < (noisy ? 0.25 : 0.30)) return VoiceVerdict.stranger;
  return VoiceVerdict.unsure;
}

bool soundsLikeHim(double likeness, {required double clearDb}) => voiceVerdict(likeness, clearDb: clearDb) == VoiceVerdict.him;

/// Sure enough to learn from: his voiceprint slowly follows how he sounds
/// through his own phone, in his own places.
bool goodToLearn(double likeness) => likeness >= 0.55;

/// His voiceprint moved a little toward a clip that was surely him.
List<double> nudgePrint(List<double> print, List<double> clip, {double weight = 0.05}) =>
    clip.length == print.length ? _mix(print, clip, weight) : print;

List<double> _mix(List<double> a, List<double> b, double w) {
  var nb = 0.0;
  for (final v in b) {
    nb += v * v;
  }
  nb = sqrt(nb);
  if (nb == 0) return a;
  final out = [for (var i = 0; i < a.length; i++) a[i] * (1 - w) + b[i] / nb * w];
  var n = 0.0;
  for (final v in out) {
    n += v * v;
  }
  n = sqrt(n);
  return n == 0 ? a : [for (final v in out) v / n];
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
