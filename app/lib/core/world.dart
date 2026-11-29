// Yura's places, day/night, Bhutan's seasons and live weather (Open-Meteo,
// free, no key).
import 'dart:convert';
import 'package:http/http.dart' as http;

class Place {
  final String id, name, about;
  final List<String> times; // which pictures exist: day and/or night
  final bool outdoor;
  final ({double x, double y, double w, double h})? window; // glass area, for weather
  const Place(this.id, this.name, this.about, this.times, {this.outdoor = false, this.window});

  bool canVisit(String time) => times.contains(time) || (time == 'night' && times.contains('day'));

  /// Picture for a time, and whether it should be darkened (a day picture used at night).
  ({String asset, bool darken}) picture(String time) => times.contains(time)
      ? (asset: 'assets/places/$id/$time.webp', darken: false)
      : (asset: 'assets/places/$id/${times.first}.webp', darken: time == 'night');
}

const places = <String, Place>{
  'room': Place('room', 'her room', "Yura's cozy room with a big window looking at Bhutan's mountains and a dzong", ['day', 'night'],
      window: (x: 0.311, y: 0.092, w: 0.395, h: 0.46)),
  'garden': Place('garden', 'the garden', 'a flower garden on a hill with purple blossom trees, a Bhutanese pavilion, lanterns and a dzong in view', ['day'],
      outdoor: true),
  'cafe': Place('cafe', 'the cafe', 'a cozy Bhutanese cafe with lanterns, cakes and a big window looking at a dzong (open in the evening)', ['night'],
      window: (x: 0.33, y: 0.13, w: 0.49, h: 0.4)),
};

/// Places some modes take her to (once those pictures exist).
const modePlaces = {'business': 'office', 'teacher': 'library'};

String seasonNow([DateTime? d]) {
  final m = (d ?? DateTime.now()).month;
  if (m >= 3 && m <= 5) return 'spring';
  if (m >= 6 && m <= 8) return 'summer';
  if (m >= 9 && m <= 11) return 'autumn';
  return 'winter';
}

class Weather {
  String kind = 'clear'; // clear, cloudy, fog, rain, snow, storm
  int? temp;
  String city = 'Thimphu';
  DateTime? sunrise, sunset;

  static const desc = {'clear': 'clear sky', 'cloudy': 'cloudy', 'fog': 'foggy', 'rain': 'raining', 'snow': 'snowing', 'storm': 'thunderstorm'};
  String get description => desc[kind] ?? kind;

  static String kindOf(int? code) {
    if (code == null || code <= 1) return 'clear';
    if (code <= 3) return 'cloudy';
    if (code == 45 || code == 48) return 'fog';
    if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) return 'rain';
    if ((code >= 71 && code <= 77) || code == 85 || code == 86) return 'snow';
    if (code >= 95) return 'storm';
    return 'cloudy';
  }

  String icon(String time) => iconFor(kind, time);
  static String iconFor(String kind, String time) => switch (kind) {
        'clear' => time == 'day' ? '☀️' : '🌙',
        'cloudy' => '☁️',
        'fog' => '🌫️',
        'rain' => '🌧️',
        'snow' => '❄️',
        _ => '⛈️',
      };

  Future<void> refresh({double? lat, double? lon, String? name}) async {
    final la = lat ?? 27.4728, lo = lon ?? 89.639;
    city = (name == null || name.isEmpty) ? 'Thimphu' : name;
    final url = Uri.parse('https://api.open-meteo.com/v1/forecast?latitude=$la&longitude=$lo'
        '&current=temperature_2m,weather_code&daily=sunrise,sunset&forecast_days=1&timezone=auto');
    final res = await http.get(url).timeout(const Duration(seconds: 15));
    final j = jsonDecode(res.body);
    kind = kindOf((j['current']?['weather_code'] as num?)?.toInt());
    temp = (j['current']?['temperature_2m'] as num?)?.round();
    final sr = (j['daily']?['sunrise'] as List?)?.firstOrNull;
    final ss = (j['daily']?['sunset'] as List?)?.firstOrNull;
    sunrise = sr == null ? null : DateTime.tryParse(sr);
    sunset = ss == null ? null : DateTime.tryParse(ss);
  }

  static Future<({double lat, double lon, String city})?> findCity(String name) async {
    final res = await http
        .get(Uri.parse('https://geocoding-api.open-meteo.com/v1/search?count=1&name=${Uri.encodeComponent(name)}'))
        .timeout(const Duration(seconds: 15));
    final g = (jsonDecode(res.body)['results'] as List?)?.firstOrNull;
    if (g == null) return null;
    return (lat: (g['latitude'] as num).toDouble(), lon: (g['longitude'] as num).toDouble(), city: g['name'] as String);
  }
}
