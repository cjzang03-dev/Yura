// More of Hiro's things Yura keeps: his idea notebook, Dzongkha words he
// teaches her, places he names ("home", "office"), and reminders tied to places.
import 'dart:math';
import 'life.dart' show newId;
import 'settings.dart';
import 'tracker.dart';

class Note {
  final String id, text, tag;
  final int at;
  Note(this.id, this.text, this.tag, this.at);
  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'tag': tag, 'at': at};
  static Note fromJson(Map<String, dynamic> j) => Note(j['id'] ?? newId(), j['text'] ?? '', j['tag'] ?? '', j['at'] ?? 0);
}

class Word {
  final String dz, en;
  Word(this.dz, this.en);
  Map<String, dynamic> toJson() => {'dz': dz, 'en': en};
  static Word fromJson(Map<String, dynamic> j) => Word(j['dz'] ?? '', j['en'] ?? '');
}

class SavedPlace {
  final String name;
  final double lat, lon;
  SavedPlace(this.name, this.lat, this.lon);
  Map<String, dynamic> toJson() => {'name': name, 'lat': lat, 'lon': lon};
  static SavedPlace fromJson(Map<String, dynamic> j) => SavedPlace(j['name'] ?? '', (j['lat'] as num).toDouble(), (j['lon'] as num).toDouble());
}

class PlaceReminder {
  final String id, place, text;
  PlaceReminder(this.id, this.place, this.text);
  Map<String, dynamic> toJson() => {'id': id, 'place': place, 'text': text};
  static PlaceReminder fromJson(Map<String, dynamic> j) => PlaceReminder(j['id'] ?? newId(), j['place'] ?? '', j['text'] ?? '');
}

/// Distance in metres between two points.
double metresBetween(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371000.0;
  double rad(double d) => d * pi / 180;
  final dLat = rad(lat2 - lat1), dLon = rad(lon2 - lon1);
  final a = sin(dLat / 2) * sin(dLat / 2) + cos(rad(lat1)) * cos(rad(lat2)) * sin(dLon / 2) * sin(dLon / 2);
  return 2 * r * asin(min(1, sqrt(a)));
}

class Extras {
  List<Note> notes = [];
  List<Word> words = [];
  List<Word> meanings = []; // Hiro's own ways of saying things: dz = what he says, en = what he means
  List<SavedPlace> places = [];
  List<PlaceReminder> placeReminders = [];
  final Tracker tracker = Tracker(); // money, habits, focus

  Future<void> load() async {
    await tracker.load();
    notes = (await Store.list('notes')).map(Note.fromJson).toList();
    words = (await Store.list('words')).map(Word.fromJson).toList();
    meanings = (await Store.list('meanings')).map(Word.fromJson).toList();
    try {
      places = (await Store.list('places')).map(SavedPlace.fromJson).toList();
    } catch (_) {
      places = [];
    }
    placeReminders = (await Store.list('placeReminders')).map(PlaceReminder.fromJson).toList();
  }

  Future<void> save() async {
    await Store.saveList('notes', notes.map((n) => n.toJson()).toList());
    await Store.saveList('words', words.map((w) => w.toJson()).toList());
    await Store.saveList('meanings', meanings.map((w) => w.toJson()).toList());
    await Store.saveList('places', places.map((p) => p.toJson()).toList());
    await Store.saveList('placeReminders', placeReminders.map((p) => p.toJson()).toList());
  }

  Future<Note?> addNote(String text, {String tag = ''}) async {
    final t = text.trim();
    if (t.isEmpty || t.length > 1000 || notes.length >= 500) return null;
    final n = Note(newId(), t, tag.trim().toLowerCase(), DateTime.now().millisecondsSinceEpoch);
    notes.add(n);
    await save();
    return n;
  }

  Future<Note?> removeNote(int n) async {
    if (n < 1 || n > notes.length) return null;
    final x = notes.removeAt(n - 1);
    await save();
    return x;
  }

  Future<Word?> addWord(String dz, String en) async {
    final d = dz.trim(), e = en.trim();
    if (d.isEmpty || e.isEmpty || words.length >= 1000) return null;
    words.removeWhere((w) => w.dz.toLowerCase() == d.toLowerCase());
    final w = Word(d, e);
    words.add(w);
    await save();
    return w;
  }

  /// "When I say X, I mean Y": learned from his corrections.
  Future<Word?> addMeaning(String said, String meant) async {
    final a = said.trim(), b = meant.trim();
    if (a.isEmpty || b.isEmpty || a.length > 200 || b.length > 300) return null;
    meanings.removeWhere((w) => w.dz.toLowerCase() == a.toLowerCase());
    final w = Word(a, b);
    meanings.add(w);
    if (meanings.length > 200) meanings.removeAt(0);
    await save();
    return w;
  }

  Future<Word?> removeMeaning(String said) async {
    final i = meanings.indexWhere((w) => w.dz.toLowerCase() == said.trim().toLowerCase());
    if (i < 0) return null;
    final w = meanings.removeAt(i);
    await save();
    return w;
  }

  Future<Word?> removeWord(String dz) async {
    final i = words.indexWhere((w) => w.dz.toLowerCase() == dz.trim().toLowerCase());
    if (i < 0) return null;
    final w = words.removeAt(i);
    await save();
    return w;
  }

  Future<SavedPlace?> savePlace(String name, double? lat, double? lon) async {
    final n = name.trim();
    if (n.isEmpty || lat == null || lon == null) return null;
    places.removeWhere((p) => p.name.toLowerCase() == n.toLowerCase());
    final p = SavedPlace(n, lat, lon);
    places.add(p);
    await save();
    return p;
  }

  SavedPlace? nearest(double? lat, double? lon, {double within = 250}) {
    if (lat == null || lon == null) return null;
    SavedPlace? best;
    var bestD = within;
    for (final p in places) {
      final d = metresBetween(lat, lon, p.lat, p.lon);
      if (d <= bestD) {
        best = p;
        bestD = d;
      }
    }
    return best;
  }

  Future<PlaceReminder?> addPlaceReminder(String place, String text) async {
    if (place.trim().isEmpty || text.trim().isEmpty) return null;
    final r = PlaceReminder(newId(), place.trim(), text.trim());
    placeReminders.add(r);
    await save();
    return r;
  }

  /// Reminders for the place Hiro just arrived at (they're removed once given).
  Future<List<PlaceReminder>> arrived(String placeName) async {
    final due = placeReminders.where((r) => r.place.toLowerCase() == placeName.toLowerCase()).toList();
    if (due.isNotEmpty) {
      placeReminders.removeWhere(due.contains);
      await save();
    }
    return due;
  }
}
