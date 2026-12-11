// How her room is lit: by the time (real sunrise and sunset for Bhutan through
// the year), the weather and the season. The pictures stay the same; only the
// light on them changes, and the sky in the windows.
import 'dart:math';
import 'dart:ui' show Color;

class RoomLight {
  /// Colour to multiply the room with (white = as drawn).
  final Color room;
  /// The same for Yura, softer: she is lit by her lamp or the window.
  final Color person;
  /// How dark it is outside (0 = full day, 1 = night).
  final double night;
  /// Sunrise / sunset glow (0..1), grey sky (0..1).
  final double golden, grey;
  /// Warm lamp light in the room (0..1), sunbeam through the window (0..1).
  final double lamp, sun;
  const RoomLight({required this.room, required this.person, required this.night, required this.golden, required this.grey, required this.lamp, required this.sun});
}

/// Sunrise and sunset in Bhutan (about 27° N), in hours: 5:15 / 19:00 in
/// June, 6:45 / 17:30 in December.
({double rise, double set}) sunTimes(DateTime now) {
  final doy = now.difference(DateTime(now.year)).inDays + 1;
  final c = cos(2 * pi * (doy - 172) / 365);
  return (rise: 6.0 - 0.75 * c, set: 18.25 + 0.75 * c);
}

double _ramp(double x, double a, double b) => ((x - a) / (b - a)).clamp(0.0, 1.0);

/// How much the weather darkens the sky (0 clear … 1 thunderstorm).
double cloudOf(String weather) => const {'cloudy': 0.35, 'fog': 0.45, 'rain': 0.6, 'storm': 0.8, 'snow': 0.3}[weather] ?? 0.0;

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t.clamp(0.0, 1.0))!;
Color _scale(Color c, double k) => Color.from(alpha: 1, red: (c.r * k).clamp(0, 1), green: (c.g * k).clamp(0, 1), blue: (c.b * k).clamp(0, 1));

RoomLight roomLight(DateTime now, {String weather = 'clear', String season = 'spring', bool ownLight = false, bool lightsOff = false}) {
  final sun = sunTimes(now);
  final h = now.hour + now.minute / 60;
  // Daylight: rises over 1.5 h around sunrise, falls over 1.5 h around sunset.
  final day = min(_ramp(h, sun.rise - 0.5, sun.rise + 1), 1 - _ramp(h, sun.set - 1, sun.set + 0.5));
  final cloud = cloudOf(weather);
  final golden = max(1 - (h - (sun.rise + 0.3)).abs(), 1 - (h - (sun.set - 0.3)).abs()).clamp(0.0, 1.0) * (1 - cloud);
  final night = 1 - day;
  final lamp = lightsOff ? 0.0 : (night + day * cloud * 0.5).clamp(0.0, 1.0);
  if (ownLight) {
    // Already drawn at night (or lit by her desk lamp): only the weather greys it a little.
    final c = _mix(const Color(0xFFFFFFFF), const Color(0xFFC9CEDA), cloud * 0.4);
    return RoomLight(room: c, person: const Color(0xFFFFFFFF), night: night, golden: 0, grey: cloud * day, lamp: 0, sun: 0);
  }
  // Brightness: night is dim (her lamp is on), a grey day is a bit dull.
  final bright = (0.42 + 0.58 * day * (1 - 0.35 * cloud)) * (lightsOff ? 0.85 : 1);
  var tint = const Color(0xFFFFFFFF);
  tint = _mix(tint, const {'winter': Color(0xFFE6EEFF), 'summer': Color(0xFFFFF6E6), 'autumn': Color(0xFFFFEEDA), 'spring': Color(0xFFFFF4F6)}[season] ?? tint, 0.6);
  tint = _mix(tint, const Color(0xFFFFC898), golden * 0.75); // sunrise / sunset
  tint = _mix(tint, const Color(0xFFB9C3DC), cloud * 0.45 * day); // grey sky light
  tint = _mix(tint, const Color(0xFF8C9BD0), night * 0.8); // blue night
  final room = _scale(tint, bright);
  final person = _mix(room, const Color(0xFFFFF4EA), 0.55 + 0.2 * lamp * night);
  return RoomLight(
    room: room,
    person: person,
    night: night,
    golden: golden,
    grey: cloud * day,
    lamp: lamp,
    sun: (day * (1 - cloud) * (1 - 0.5 * golden)).clamp(0.0, 1.0) * (h < 12 ? 1 : 0.8),
  );
}
