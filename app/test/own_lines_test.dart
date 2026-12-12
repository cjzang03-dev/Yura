import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yura/core/own_lines.dart';
import 'package:yura/core/places.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('she never says the same quick line twice, and writes new ones', () async {
    var batch = 0;
    List<String>? lastAvoid;
    final own = OwnLines()
      ..write = (what, avoid, {sound = false}) async {
        lastAvoid = avoid;
        batch++;
        return [for (var i = 0; i < 5; i++) 'Next one, batch $batch line $i ⏭️'];
      };
    await own.fill('music_next');
    final said = <String>{};
    for (var i = 0; i < 12; i++) {
      final l = own.take('music_next');
      if (l == null) {
        await Future.delayed(Duration.zero);
        continue;
      }
      expect(said.add(l), isTrue, reason: 'repeated: $l');
      await Future.delayed(Duration.zero); // let refills finish
    }
    expect(batch, greaterThan(1)); // she wrote more when they ran low
    expect(lastAvoid, isNotEmpty); // and was told what she already said
  });

  test('her lines keep the song name where it belongs', () async {
    final own = OwnLines()..write = (what, avoid, {sound = false}) async => ['Playing {x} for you 🎵', 'Here you go', '{x}, nice pick'];
    await own.fill('play_song');
    final got = [own.take('play_song', x: 'Coldplay'), own.take('play_song', x: 'Coldplay')];
    expect(got.every((l) => l != null && l.contains('Coldplay')), isTrue); // "Here you go" (no song) was dropped
  });

  test('no lines yet: nothing to say instead of a fixed one', () {
    expect(OwnLines().take('torch_on'), isNull);
  });

  test('her brain\'s answer becomes clean lines', () {
    final l = parseOwnLines('1. "Torch on, scaredy-cat 🔦"\n- Lights!\n\n*smiles*\n2) There you go');
    expect(l, ['Torch on, scaredy-cat 🔦', 'Lights!', 'There you go']);
    expect(parseOwnLines('Mm?\nHmm, let me see what you mean by that here', sound: true), ['Mm?']);
  });

  test('every quick moment is described for her', () {
    for (final k in ['music_next', 'camera_open', 'poke', 'woken', 'missed', 'sent']) {
      expect(ownMoments[k], isNotNull, reason: k);
    }
  });

  test('she knows which landmark is close in Bhutan', () {
    // Standing at the Punakha Dzong bridge.
    final near = landmarksNear(27.5835, 89.8625);
    expect(near.first.l.name, 'Punakha Dzong');
    expect(near.first.m, lessThan(200));
    expect(nearLandmark(27.4906, 89.6348), 'near Tashichho Dzong');
    expect(nearLandmark(27.0, 90.0), ''); // nowhere famous
    expect(direction(27.48, 89.63, 27.49, 89.63), 'north');
    expect(direction(27.48, 89.63, 27.47, 89.64), 'south-east');
    final t = placesText(27.5835, 89.8625, [const NearPlace('Mo Chhu Cafe', 'cafe', 27.5840, 89.8630)], town: 'Punakha, Bhutan');
    expect(t, contains('Punakha Dzong'));
    expect(t, contains('Zhabdrung'));
    expect(t, contains('Mo Chhu Cafe (cafe)'));
  });
}
