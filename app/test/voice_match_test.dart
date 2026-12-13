import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/voice_match.dart';

void main() {
  test('voiceprints: same direction is alike, average keeps it', () {
    final a = [1.0, 0.0, 0.0], b = [0.9, 0.1, 0.0], c = [0.0, 1.0, 0.0];
    expect(voiceLikeness(a, b), greaterThan(0.9));
    expect(voiceLikeness(a, c), closeTo(0, 1e-9));
    final p = averagePrint([a, b, [2.0, 0.0, 0.0]]);
    expect(voiceLikeness(p, a), greaterThan(0.95));
    expect(voiceLikeness(a, const []), 0);
  });

  test('only clearly someone else is ignored; never in a noisy place', () {
    expect(clearlySomeoneElse(0.1, clearDb: 20), isTrue); // someone else, quiet room
    expect(clearlySomeoneElse(0.5, clearDb: 20), isFalse); // Hiro
    expect(clearlySomeoneElse(0.25, clearDb: 10), isFalse); // a bit noisy: less strict
    expect(clearlySomeoneElse(0.1, clearDb: 5), isFalse); // strong wind: never shut out
  });

  test('16-bit sound to samples (with or without the WAV header)', () {
    final b = ByteData(4)
      ..setInt16(0, 16384, Endian.little)
      ..setInt16(2, -32768, Endian.little);
    final pcm = b.buffer.asUint8List();
    expect(pcmToSamples(pcm), [0.5, -1.0]);
    expect(pcmToSamples(Uint8List.fromList([...List.filled(44, 0), ...pcm]), wav: true), [0.5, -1.0]);
  });

  test('without her name she must be sure it is him', () {
    expect(sureItsHim(0.6), isTrue);
    expect(sureItsHim(0.3), isFalse);
  });
}
