// Where Hiro is, in detail: Bhutan's main landmarks (built in, works offline)
// plus every named place right around him from OpenStreetMap (online, free).
// Used in camera mode so Yura can say "That's Punakha Dzong!" and tell him
// about it, and in normal chat when he's near a landmark.
// Privacy: only a position rounded to about 100 m goes to OpenStreetMap,
// only while camera mode is open. Nothing is saved.
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

class Landmark {
  final String name, town, about;
  final double lat, lon;
  const Landmark(this.name, this.town, this.lat, this.lon, this.about);
}

/// Bhutan's well-known places (positions are close, not exact).
const bhutanLandmarks = <Landmark>[
  // Thimphu
  Landmark(
    'Tashichho Dzong',
    'Thimphu',
    27.4906,
    89.6345,
    'Seat of the government, the King\'s throne room and the summer home of the central monk body; rebuilt in its present form in the 1960s under the Third King.',
  ),
  Landmark(
    'National Memorial Chorten',
    'Thimphu',
    27.4733,
    89.6417,
    'Built in 1974 in memory of the Third King, Jigme Dorji Wangchuck; people walk around it all day, spinning the prayer wheels.',
  ),
  Landmark(
    'Buddha Dordenma',
    'Thimphu',
    27.4430,
    89.6450,
    'A giant gilded bronze Buddha (about 51 m) at Kuensel Phodrang, finished in 2015, filled with over 100,000 small Buddha statues; looks over the whole valley.',
  ),
  Landmark(
    'Simtokha Dzong',
    'Thimphu',
    27.4373,
    89.6758,
    'Built in 1629 by Zhabdrung Ngawang Namgyal, one of the oldest dzongs in Bhutan; it has long been a place for Dzongkha and Buddhist studies.',
  ),
  Landmark(
    'Changangkha Lhakhang',
    'Thimphu',
    27.4762,
    89.6302,
    'A temple from the 12th century on a ridge above Thimphu; parents bring newborn babies here for blessings and names.',
  ),
  Landmark(
    'Motithang Takin Preserve',
    'Thimphu',
    27.4920,
    89.6240,
    'Home of takins, Bhutan\'s national animal, which legend says Drukpa Kunley made from a goat\'s head and a cow\'s bones.',
  ),
  Landmark('Clock Tower Square', 'Thimphu', 27.4725, 89.6390, 'The open square in the middle of Thimphu town, with shops and cafés around it.'),
  Landmark(
    'Centenary Farmers Market',
    'Thimphu',
    27.4790,
    89.6370,
    'Thimphu\'s big weekend market by the Wang Chhu river: chillies, cheese, vegetables, and the little cantilever footbridge next to it.',
  ),
  Landmark('Folk Heritage Museum', 'Thimphu', 27.4800, 89.6330, 'A traditional farmhouse turned into a museum of old village life.'),
  Landmark(
    'Cheri Monastery',
    'Thimphu',
    27.6000,
    89.6400,
    'Founded in 1620 by Zhabdrung Ngawang Namgyal, the first monastery he built in Bhutan; a short hike up from the road end.',
  ),
  Landmark('Tango Monastery', 'Thimphu', 27.5950, 89.6370, 'A monastery and Buddhist university on a hill north of Thimphu.'),
  Landmark(
    'Dochula Pass',
    'Thimphu–Punakha road',
    27.4910,
    89.7490,
    'Pass at about 3,100 m with 108 chortens built for Bhutan\'s soldiers after 2003; on clear days you can see the high Himalaya.',
  ),
  // Punakha / Wangdue
  Landmark(
    'Punakha Dzong',
    'Punakha',
    27.5830,
    89.8630,
    'Built in 1637–38 by Zhabdrung Ngawang Namgyal where the Pho Chhu and Mo Chhu rivers meet; the old capital, winter home of the monk body, and where the King\'s royal wedding took place in 2011.',
  ),
  Landmark(
    'Punakha Suspension Bridge',
    'Punakha',
    27.5920,
    89.8590,
    'One of the longest suspension bridges in Bhutan, covered in prayer flags, over the Po Chhu.',
  ),
  Landmark(
    'Chimi Lhakhang',
    'Punakha',
    27.5280,
    89.8650,
    'The temple of Drukpa Kunley, the "Divine Madman"; couples come here to pray for children, and the village is famous for its painted phalluses.',
  ),
  Landmark(
    'Khamsum Yulley Namgyal Chorten',
    'Punakha',
    27.6310,
    89.8530,
    'A chorten on a hill above the Punakha valley, built by a Queen Mother, with lovely views of the rice fields.',
  ),
  Landmark('Wangdue Phodrang Dzong', 'Wangdue', 27.4870, 89.8990, 'Founded in 1638 on a ridge above the rivers; it burned in 2012 and was rebuilt.'),
  Landmark('Gangtey Monastery', 'Phobjikha', 27.4630, 90.1820, 'A monastery above the Phobjikha valley, where rare black-necked cranes come for the winter.'),
  // Paro / Haa
  Landmark(
    'Paro Taktsang (Tiger\'s Nest)',
    'Paro',
    27.4917,
    89.3633,
    'A monastery on a cliff about 900 m above the valley; Guru Rinpoche is said to have flown here on a tigress and meditated in its cave. Built in 1692.',
  ),
  Landmark(
    'Rinpung Dzong',
    'Paro',
    27.4285,
    89.4160,
    'Built in 1646 by Zhabdrung Ngawang Namgyal; home of the Paro Tshechu festival, reached by a covered wooden bridge.',
  ),
  Landmark('National Museum (Ta Dzong)', 'Paro', 27.4310, 89.4140, 'An old round watchtower above Rinpung Dzong that became Bhutan\'s National Museum.'),
  Landmark(
    'Kyichu Lhakhang',
    'Paro',
    27.4440,
    89.3790,
    'One of the oldest temples in Bhutan, said to be built in the 7th century by the Tibetan king Songtsen Gampo.',
  ),
  Landmark(
    'Drukgyel Dzong',
    'Paro',
    27.5000,
    89.3270,
    'A fortress built to mark a victory over Tibetan invaders in the 1600s; it burned in 1951 and has been restored.',
  ),
  Landmark('Paro Airport', 'Paro', 27.4032, 89.4246, 'Bhutan\'s international airport, famous for its tricky landing between the mountains.'),
  Landmark('Chele La', 'Paro–Haa road', 27.3700, 89.3500, 'A high mountain pass (about 3,900 m) between Paro and Haa, full of prayer flags.'),
  Landmark('Lhakhang Karpo', 'Haa', 27.3680, 89.2830, 'The "White Temple" of Haa, with its partner the Black Temple, Lhakhang Nagpo.'),
  // Centre and east
  Landmark(
    'Trongsa Dzong',
    'Trongsa',
    27.4990,
    90.5060,
    'The largest dzong in Bhutan and the ancestral seat of the Wangchuck royal family; the Crown Prince traditionally serves first as Trongsa Penlop.',
  ),
  Landmark('Jakar Dzong', 'Bumthang', 27.5490, 90.7450, 'The dzong of Bumthang, its name is often told as "castle of the white bird".'),
  Landmark(
    'Jambay Lhakhang',
    'Bumthang',
    27.5880,
    90.7370,
    'One of the oldest temples in Bhutan, said to be built in the 7th century by Songtsen Gampo; famous for its fire festival.',
  ),
  Landmark('Kurjey Lhakhang', 'Bumthang', 27.5970, 90.7400, 'A temple where Guru Rinpoche is said to have left the imprint of his body in a rock.'),
  Landmark('Trashigang Dzong', 'Trashigang', 27.3330, 91.5540, 'A dzong from the 1600s high on a spur above the river, guarding the east.'),
  Landmark('Mongar Dzong', 'Mongar', 27.2740, 91.2400, 'The dzong of Mongar town in the east.'),
  Landmark('Lhuentse Dzong', 'Lhuentse', 27.6600, 91.1830, 'In the ancestral land of the Wangchuck family (Kurtoe), known for its fine kishuthara weaving.'),
  Landmark('Gasa Dzong', 'Gasa', 27.9100, 89.7270, 'A remote dzong in the north; Gasa is known for its hot springs.'),
  // South
  Landmark('Bhutan Gate', 'Phuentsholing', 26.8520, 89.3880, 'The traditional gate between Phuentsholing and Jaigaon in India.'),
];

double distanceM(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371000.0;
  final dLat = (lat2 - lat1) * pi / 180, dLon = (lon2 - lon1) * pi / 180;
  final a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * pi / 180) * cos(lat2 * pi / 180) * sin(dLon / 2) * sin(dLon / 2);
  return 2 * r * asin(sqrt(a));
}

/// Which way a place is from him: "north", "south-east"…
String direction(double lat1, double lon1, double lat2, double lon2) {
  final y = sin((lon2 - lon1) * pi / 180) * cos(lat2 * pi / 180);
  final x = cos(lat1 * pi / 180) * sin(lat2 * pi / 180) - sin(lat1 * pi / 180) * cos(lat2 * pi / 180) * cos((lon2 - lon1) * pi / 180);
  final b = (atan2(y, x) * 180 / pi + 360) % 360;
  const names = ['north', 'north-east', 'east', 'south-east', 'south', 'south-west', 'west', 'north-west'];
  return names[((b + 22.5) % 360 ~/ 45)];
}

String distanceText(double m) => m < 1000 ? '${(m / 10).round() * 10} m' : '${(m / 1000).toStringAsFixed(1)} km';

/// Known landmarks within [km], closest first.
List<({Landmark l, double m})> landmarksNear(double lat, double lon, {double km = 3}) {
  final list = [for (final l in bhutanLandmarks) (l: l, m: distanceM(lat, lon, l.lat, l.lon))]..sort((a, b) => a.m.compareTo(b.m));
  return list.where((x) => x.m <= km * 1000).toList();
}

class NearPlace {
  final String name, kind;
  final double lat, lon;
  const NearPlace(this.name, this.kind, this.lat, this.lon);
}

/// What kind of place an OpenStreetMap entry is, in plain words.
String placeKind(Map tags) {
  String? t(String k) => tags[k] is String ? tags[k] as String : null;
  final religion = t('religion');
  if (t('building') == 'temple' || (t('amenity') == 'place_of_worship' && religion == 'buddhist')) return 'temple / lhakhang';
  if (t('historic') == 'castle' || t('castle_type') != null) return 'dzong / fortress';
  if (t('historic') == 'monument' || t('historic') == 'memorial') return 'monument / chorten';
  if (t('man_made') == 'stupa' || t('building') == 'stupa') return 'chorten';
  if (t('historic') == 'monastery' || t('amenity') == 'monastery') return 'monastery';
  if (t('amenity') == 'place_of_worship') return 'place of worship';
  if (t('tourism') != null) return t('tourism')!.replaceAll('_', ' ');
  if (t('historic') != null) return 'historic ${t('historic')!.replaceAll('_', ' ')}';
  if (t('amenity') != null) return t('amenity')!.replaceAll('_', ' ');
  if (t('shop') != null) return '${t('shop')!.replaceAll('_', ' ')} shop';
  if (t('leisure') != null) return t('leisure')!.replaceAll('_', ' ');
  if (t('bridge') != null || t('man_made') == 'bridge') return 'bridge';
  if (t('natural') != null) return t('natural')!.replaceAll('_', ' ');
  return 'place';
}

/// Named places within [radius] metres, from OpenStreetMap (free, no key).
Future<List<NearPlace>> osmNear(double lat, double lon, {int radius = 600}) async {
  final la = (lat * 1000).round() / 1000, lo = (lon * 1000).round() / 1000; // about 100 m
  final q =
      '[out:json][timeout:12];('
      'nwr(around:$radius,$la,$lo)[name][~"^(historic|tourism|amenity|shop|leisure|man_made|building|natural)\$"~"."];'
      'way(around:$radius,$la,$lo)[name][bridge];'
      ');out center 60;';
  final res = await http.post(Uri.parse('https://overpass-api.de/api/interpreter'), body: {'data': q}).timeout(const Duration(seconds: 15));
  if (res.statusCode != 200) return [];
  final els = (jsonDecode(utf8.decode(res.bodyBytes))['elements'] as List?) ?? [];
  final out = <NearPlace>[];
  final seen = <String>{};
  for (final e in els) {
    final tags = (e['tags'] as Map?) ?? {};
    final name = (tags['name:en'] ?? tags['name'])?.toString() ?? '';
    final pLat = (e['lat'] ?? e['center']?['lat']) as num?, pLon = (e['lon'] ?? e['center']?['lon']) as num?;
    if (name.isEmpty || pLat == null || pLon == null || !seen.add(name.toLowerCase())) continue;
    if (tags['building'] == 'yes' && tags.length <= 3) continue; // a plain building with a name
    out.add(NearPlace(name, placeKind(tags), pLat.toDouble(), pLon.toDouble()));
  }
  return out;
}

/// The places part of her brain's context: what's around him and what she knows.
String placesText(double lat, double lon, List<NearPlace> osm, {String town = ''}) {
  final known = landmarksNear(lat, lon, km: 3);
  final near = [...osm]..sort((a, b) => distanceM(lat, lon, a.lat, a.lon).compareTo(distanceM(lat, lon, b.lat, b.lon)));
  // Temples, dzongs and sights first; then the rest (cafés, shops).
  bool sight(NearPlace p) => !RegExp(r'shop|restaurant|cafe|fast food|bank|atm|fuel|parking|pharmacy|toilets').hasMatch(p.kind);
  final ordered = [...near.where(sight), ...near.where((p) => !sight(p))].take(25);
  final b = StringBuffer('WHERE HIRO IS RIGHT NOW (live GPS, about 100 m accuracy)${town.isEmpty ? '' : ': $town'}\n');
  if (known.isNotEmpty) {
    b.writeln('Famous places close by (with facts you can trust):');
    for (final k in known.take(5)) {
      b.writeln('- ${k.l.name}, ${k.l.town}: ${distanceText(k.m)} ${direction(lat, lon, k.l.lat, k.l.lon)} of him. ${k.l.about}');
    }
  }
  if (ordered.isNotEmpty) {
    b.writeln('Named places around him (map):');
    for (final p in ordered) {
      b.writeln('- ${p.name} (${p.kind}), ${distanceText(distanceM(lat, lon, p.lat, p.lon))} ${direction(lat, lon, p.lat, p.lon)}');
    }
  }
  if (known.isEmpty && ordered.isEmpty) b.writeln('No named places found right around him.');
  b.write(
    'Use this to know what he is looking at: if the camera shows a dzong, temple, chorten or building and one of these is close, '
    'name it and share a real, interesting fact about it. Bhutan is not well known, so trust this list over your guesses; '
    'if you are not sure which place it is, say what it might be instead of inventing a name or facts.',
  );
  return b.toString();
}

/// One short line for normal chat: "near Tashichho Dzong" when he's close to a landmark.
String nearLandmark(double? lat, double? lon) {
  if (lat == null || lon == null) return '';
  final k = landmarksNear(lat, lon, km: 1.2);
  return k.isEmpty ? '' : 'near ${k.first.l.name}';
}
