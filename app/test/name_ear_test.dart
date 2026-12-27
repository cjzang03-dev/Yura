import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/name_ear.dart';

/// [ms] of sound at a loudness (0 = silence, 1 = loud voice).
Uint8List sound(int ms, double loud, {int seed = 1}) {
  final n = 16 * ms;
  final b = ByteData(n * 2);
  final r = Random(seed);
  for (var i = 0; i < n; i++) {
    final noise = (r.nextDouble() - 0.5) * 60; // a quiet room
    final voice = loud * 9000 * sin(i * 2 * pi * 220 / 16000);
    b.setInt16(i * 2, (noise + voice).round().clamp(-32768, 32767), Endian.little);
  }
  return b.buffer.asUint8List();
}

void main() {
  test('a short call is caught; silence and long talking are not', () {
    final d = BurstDetector();
    // Quiet room, then "Hey Yura" (about 0.9 s), then quiet.
    var out = <Uint8List>[];
    out += d.add(sound(1500, 0));
    expect(out, isEmpty);
    out += d.add(sound(900, 0.6));
    out += d.add(sound(1000, 0));
    expect(out.length, 1);
    expect(out.first.length, greaterThan(16 * 900 * 2)); // the whole call, plus a little before

    // A cough-like click (too short) is ignored.
    out = d.add(sound(150, 0.8)) + d.add(sound(1000, 0));
    expect(out, isEmpty);

    // Long talking (TV, a long chat) is ignored.
    out = d.add(sound(7000, 0.5)) + d.add(sound(1000, 0));
    expect(out, isEmpty);

    // Fed in small pieces, like the microphone does.
    out = [];
    final call = sound(1500, 0) + sound(1200, 0.5) + sound(1000, 0);
    for (var i = 0; i < call.length; i += 640) {
      out += d.add(Uint8List.fromList(call.sublist(i, min(i + 640, call.length))));
    }
    expect(out.length, 1);
  });

  test('music that never stops: "Hey Yura" over it is still caught', () {
    final d = BurstDetector();
    var out = <Uint8List>[];
    out += d.add(sound(1000, 0));
    // A song keeps playing (no pauses) for 12 seconds…
    for (var i = 0; i < 24; i++) {
      out += d.add(sound(500, 0.12, seed: i));
    }
    expect(out, isEmpty);
    // …then Hiro calls her, clearly louder than the song, and the song goes on.
    out += d.add(sound(900, 0.6));
    for (var i = 0; i < 4; i++) {
      out += d.add(sound(500, 0.12, seed: 50 + i));
    }
    expect(out.length, 1);
  });

  test('wind filter: deep rumble counts much less than a voice', () {
    Uint8List tone(double hz) {
      final b = ByteData(3200);
      for (var i = 0; i < 1600; i++) {
        b.setInt16(i * 2, (8000 * sin(2 * pi * hz * i / 16000)).round(), Endian.little);
      }
      return b.buffer.asUint8List();
    }

    final wind = VoiceLevel(), voice = VoiceLevel();
    wind.db(tone(60));
    voice.db(tone(1000));
    final w = wind.db(tone(60)), v = voice.db(tone(1000));
    expect(v - w, greaterThan(12)); // same loudness, but the wind is mostly gone
  });

  test('without her name: real words to her, not a lone "hmm"', () {
    expect(talkedToHer('Open YouTube'), isTrue);
    expect(talkedToHer('What about tomorrow?'), isTrue);
    expect(talkedToHer('Hmm.'), isFalse);
    expect(talkedToHer('Okay okay'), isFalse);
    expect(talkedToHer('Wow'), isFalse);
  });

  test('right after she talks a long answer, a soft "Yura" is still heard', () async {
    var talking = true;
    final heard = <String>[];
    final ear = NameEar(check: (_) async => 'Yura', hasName: (t) => t.contains('Yura'), found: heard.add, busy: () => talking);
    ear.hearForTest(sound(1000, 0)); // the quiet room
    for (var i = 0; i < 20; i++) {
      ear.hearForTest(sound(500, 0.5, seed: i)); // her own loud voice for 10 s
    }
    talking = false;
    ear.hearForTest(sound(300, 0));
    ear.hearForTest(sound(900, 0.06)); // him, softly, from across the room
    ear.hearForTest(sound(1000, 0));
    await Future.delayed(const Duration(milliseconds: 50));
    expect(heard, ['Yura']);
  });
}
