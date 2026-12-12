// Where Hiro is. GPS works without internet; the town name is looked up
// online once and remembered for offline use.
// Privacy: the exact position stays on the phone. Her brain only gets the
// town name; the weather service gets a position rounded to about 1 km.
import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'settings.dart';

class Here {
  double? lat, lon;
  String place = '';
  DateTime? at;
  bool allowed = false;

  /// Rounded position for outside services (about 1 km).
  double? get roughLat => lat == null ? null : (lat! * 100).round() / 100;
  double? get roughLon => lon == null ? null : (lon! * 100).round() / 100;

  Future<void> load() async {
    final raw = await Store.getString('here');
    if (raw == null) return;
    try {
      final j = jsonDecode(raw);
      lat = (j['lat'] as num?)?.toDouble();
      lon = (j['lon'] as num?)?.toDouble();
      place = j['place'] ?? '';
      at = j['at'] == null ? null : DateTime.fromMillisecondsSinceEpoch(j['at']);
    } catch (_) {}
  }

  Future<void> _save() => Store.setString('here', jsonEncode({'lat': lat, 'lon': lon, 'place': place, 'at': at?.millisecondsSinceEpoch}));

  /// Asks permission if needed. Returns true when Yura may use the location.
  Future<bool> ensurePermission({bool ask = true}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return allowed = false;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied && ask) p = await Geolocator.requestPermission();
      return allowed = p == LocationPermission.always || p == LocationPermission.whileInUse;
    } catch (_) {
      return allowed = false;
    }
  }

  /// Updates the position (works offline) and, when online, the town name.
  Future<bool> update({bool ask = true}) async {
    if (!await ensurePermission(ask: ask)) return false;
    Position? pos;
    try {
      pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 25)),
      );
    } catch (_) {
      try {
        pos = await Geolocator.getLastKnownPosition();
      } catch (_) {}
    }
    if (pos == null) return false;
    final moved = lat == null || Geolocator.distanceBetween(lat!, lon!, pos.latitude, pos.longitude) > 1500;
    lat = pos.latitude;
    lon = pos.longitude;
    at = DateTime.now();
    if (moved || place.isEmpty) {
      try {
        final res = await http
            .get(Uri.parse('https://api.bigdatacloud.net/data/reverse-geocode-client?latitude=$roughLat&longitude=$roughLon&localityLanguage=en'))
            .timeout(const Duration(seconds: 12));
        final j = jsonDecode(res.body);
        final town = [j['city'], j['locality'], j['principalSubdivision']].firstWhere((x) => x is String && x.isNotEmpty, orElse: () => '');
        final country = j['countryName'] is String ? j['countryName'] as String : '';
        if (town.isNotEmpty) place = country.isNotEmpty && !town.contains(country) ? '$town, $country' : town;
      } catch (_) {/* offline: keep the last known name */}
    }
    await _save();
    return true;
  }

  String get town => place.split(',').first.trim();

  /// A precise position (for camera mode, to know which building he's looking at).
  /// Stays on the phone; updates [lat]/[lon] but doesn't look up the town.
  Future<({double lat, double lon})?> precise() async {
    if (!await ensurePermission(ask: false)) return null;
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
      lat = p.latitude;
      lon = p.longitude;
      at = DateTime.now();
      return (lat: p.latitude, lon: p.longitude);
    } catch (_) {
      return lat == null ? null : (lat: lat!, lon: lon!);
    }
  }
}
