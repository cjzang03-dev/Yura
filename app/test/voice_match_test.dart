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

  test('she answers only when she is sure it is him', () {
    expect(soundsLikeHim(0.6, clearDb: 20), isTrue); // Hiro
    expect(soundsLikeHim(0.33, clearDb: 20), isFalse); // someone with a similar voice
    expect(soundsLikeHim(0.1, clearDb: 5), isFalse); // someone else, even in wind
    expect(soundsLikeHim(0.37, clearDb: 8), isTrue); // Hiro in the wind: a bit less strict
    expect(voiceVerdict(0.6, clearDb: 20), VoiceVerdict.him);
    expect(voiceVerdict(0.34, clearDb: 20), VoiceVerdict.unsure); // she asks him to say it again
    expect(voiceVerdict(0.15, clearDb: 20), VoiceVerdict.stranger);
    expect(voiceVerdict(0.28, clearDb: 5), VoiceVerdict.unsure); // windy: not turned away yet
    expect(voiceVerdict(0.2, clearDb: 5), VoiceVerdict.stranger);
  });

  test('she learns from clips that were surely him', () {
    expect(goodToLearn(0.6), isTrue);
    expect(goodToLearn(0.45), isFalse);
    final p = nudgePrint([1.0, 0.0], [0.0, 1.0]);
    expect(p[0], greaterThan(0.9)); // only a small step
    expect(voiceLikeness(p, [1.0, 0.0]), lessThan(1.0));
  });

  test('16-bit sound to samples (with or without the WAV header)', () {
    final b = ByteData(4)
      ..setInt16(0, 16384, Endian.little)
      ..setInt16(2, -32768, Endian.little);
    final pcm = b.buffer.asUint8List();
    expect(pcmToSamples(pcm), [0.5, -1.0]);
    expect(pcmToSamples(Uint8List.fromList([...List.filled(44, 0), ...pcm]), wav: true), [0.5, -1.0]);
  });
}
