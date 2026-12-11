import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/room_light.dart';
import 'package:yura/core/scenes.dart';

double lum(RoomLight l) => (l.room.r + l.room.g + l.room.b) / 3;

void main() {
  test('sunrise and sunset follow the year in Bhutan', () {
    final june = sunTimes(DateTime(2026, 6, 21));
    final dec = sunTimes(DateTime(2026, 12, 21));
    expect(june.rise, closeTo(5.25, 0.05));
    expect(june.set, closeTo(19.0, 0.05));
    expect(dec.rise, closeTo(6.75, 0.05));
    expect(dec.set, closeTo(17.5, 0.05));
  });

  test('the room is bright at noon, golden at sunset, dim at night', () {
    final noon = roomLight(DateTime(2026, 4, 10, 12));
    final dusk = roomLight(DateTime(2026, 4, 10, 18, 0));
    final night = roomLight(DateTime(2026, 4, 10, 23));
    expect(noon.night, 0);
    expect(night.night, 1);
    expect(lum(noon), greaterThan(lum(dusk)));
    expect(lum(dusk), greaterThan(lum(night)));
    expect(dusk.golden, greaterThan(0.3));
    expect(night.lamp, 1); // her lamp is on
    expect(noon.lamp, 0);
    // 6 pm is still day in June but already dark in December.
    expect(roomLight(DateTime(2026, 6, 21, 18)).night, lessThan(0.2));
    expect(roomLight(DateTime(2026, 12, 21, 18, 30)).night, greaterThan(0.8));
  });

  test('weather and season change the light', () {
    final clear = roomLight(DateTime(2026, 4, 10, 12));
    final rain = roomLight(DateTime(2026, 4, 10, 12), weather: 'rain');
    final storm = roomLight(DateTime(2026, 4, 10, 12), weather: 'storm');
    expect(lum(clear), greaterThan(lum(rain)));
    expect(lum(rain), greaterThan(lum(storm)));
    expect(rain.grey, greaterThan(0.5));
    expect(rain.sun, lessThan(clear.sun));
    expect(rain.lamp, greaterThan(0)); // gloomy day: lamp on
    final winter = roomLight(DateTime(2026, 1, 10, 12), season: 'winter');
    final summer = roomLight(DateTime(2026, 1, 10, 12), season: 'summer');
    expect(winter.room.b - winter.room.r, greaterThan(summer.room.b - summer.room.r)); // cooler
    // Asleep: lights off, darker.
    expect(lum(roomLight(DateTime(2026, 4, 10, 23), lightsOff: true)), lessThan(lum(roomLight(DateTime(2026, 4, 10, 23)))));
  });

  test('window data matches the pictures', () {
    for (final e in yuraWindows.entries) {
      expect(yuraPics.containsKey(e.key), isTrue, reason: e.key);
      for (final r in e.value) {
        expect(r[0] < r[2] && r[1] < r[3], isTrue);
        expect(r.every((v) => v >= 0 && v <= 1), isTrue);
      }
    }
  });
}
