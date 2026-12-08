// Hiro's little trackers that Yura keeps for him by voice:
// - money he spends (in Ngultrum, Nu),
// - habits with streaks (water, workout, reading…),
// - focus sessions on his work and projects.
import 'dart:convert';
import 'dart:math';
import 'life.dart' show newId;
import 'settings.dart';
import 'util.dart';

class Spend {
  final String id, cat, what;
  final double amount;
  final int at;
  Spend(this.id, this.amount, this.cat, this.what, this.at);
  Map<String, dynamic> toJson() => {'id': id, 'amount': amount, 'cat': cat, 'what': what, 'at': at};
  static Spend fromJson(Map<String, dynamic> j) => Spend(j['id'] ?? newId(), (j['amount'] as num?)?.toDouble() ?? 0, j['cat'] ?? 'other', j['what'] ?? '', j['at'] ?? 0);
  DateTime get when => DateTime.fromMillisecondsSinceEpoch(at);
}

class FocusLog {
  final String project;
  final int minutes, at;
  FocusLog(this.project, this.minutes, this.at);
  Map<String, dynamic> toJson() => {'project': project, 'minutes': minutes, 'at': at};
  static FocusLog fromJson(Map<String, dynamic> j) => FocusLog(j['project'] ?? 'work', j['minutes'] ?? 0, j['at'] ?? 0);
  DateTime get when => DateTime.fromMillisecondsSinceEpoch(at);
}

/// "350" "Nu 1,200" "1.5k" → 350, 1200, 1500
double? parseAmount(String s) {
  final m = RegExp(r'(\d[\d,]*(?:\.\d+)?)\s*(k)?', caseSensitive: false).firstMatch(s);
  if (m == null) return null;
  final v = double.tryParse(m.group(1)!.replaceAll(',', ''));
  if (v == null) return null;
  return m.group(2) != null ? v * 1000 : v;
}

String nu(double v) => 'Nu ${v == v.roundToDouble() ? v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',') : v.toStringAsFixed(2)}';

class Tracker {
  List<Spend> spends = [];
  Map<String, List<String>> habits = {}; // habit → days done (yyyy-mm-dd)
  List<FocusLog> focus = [];
  ({String project, int minutes, DateTime start})? session;
  double budget = 0; // monthly budget in Nu (0 = none)

  Future<void> load() async {
    try {
      spends = (await Store.list('spends')).map(Spend.fromJson).toList();
      focus = (await Store.list('focus')).map(FocusLog.fromJson).toList();
      final h = await Store.getString('habits');
      if (h != null) habits = (jsonDecode(h) as Map<String, dynamic>).map((k, v) => MapEntry(k, List<String>.from(v as List)));
      final s = await Store.getString('focusSession');
      if (s != null && s.isNotEmpty) {
        final j = jsonDecode(s);
        session = (project: j['project'] as String, minutes: j['minutes'] as int, start: DateTime.fromMillisecondsSinceEpoch(j['start'] as int));
      }
      budget = double.tryParse(await Store.getString('budget') ?? '') ?? 0;
    } catch (_) {}
  }

  Future<void> save() async {
    // Keep about a year of money and focus history.
    final cutoff = DateTime.now().subtract(const Duration(days: 400)).millisecondsSinceEpoch;
    spends.removeWhere((s) => s.at < cutoff);
    focus.removeWhere((f) => f.at < cutoff);
    await Store.saveList('spends', spends.map((s) => s.toJson()).toList());
    await Store.saveList('focus', focus.map((f) => f.toJson()).toList());
    await Store.setString('habits', jsonEncode(habits));
    final s = session;
    await Store.setString('focusSession', s == null ? '' : jsonEncode({'project': s.project, 'minutes': s.minutes, 'start': s.start.millisecondsSinceEpoch}));
    await Store.setString('budget', budget.toString());
  }

  /* ---------- money ---------- */
  Future<Spend?> spend(double amount, String cat, String what) async {
    if (amount <= 0 || amount > 10000000) return null;
    final s = Spend(newId(), amount, cat.trim().isEmpty ? 'other' : cat.trim().toLowerCase(), what.trim(), DateTime.now().millisecondsSinceEpoch);
    spends.add(s);
    await save();
    return s;
  }

  Future<Spend?> removeLastSpend() async {
    if (spends.isEmpty) return null;
    final s = spends.removeLast();
    await save();
    return s;
  }

  double spentSince(DateTime from) => spends.where((s) => !s.when.isBefore(from)).fold(0.0, (a, s) => a + s.amount);

  Map<String, double> byCategory(DateTime from) {
    final out = <String, double>{};
    for (final s in spends.where((s) => !s.when.isBefore(from))) {
      out[s.cat] = (out[s.cat] ?? 0) + s.amount;
    }
    return Map.fromEntries(out.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));
  }

  /* ---------- habits ---------- */
  Future<int> habitDone(String name, [DateTime? on]) async {
    final h = name.trim().toLowerCase();
    if (h.isEmpty) return 0;
    final day = dayKey(on ?? DateTime.now());
    final days = habits.putIfAbsent(h, () => []);
    if (!days.contains(day)) days.add(day);
    await save();
    return streak(h);
  }

  Future<bool> removeHabit(String name) async {
    final ok = habits.remove(name.trim().toLowerCase()) != null;
    if (ok) await save();
    return ok;
  }

  /// Days in a row up to today (or up to yesterday, if not done yet today).
  int streak(String name, [DateTime? today]) {
    final days = habits[name.trim().toLowerCase()]?.toSet() ?? {};
    var d = today ?? DateTime.now();
    if (!days.contains(dayKey(d))) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (days.contains(dayKey(d))) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  /* ---------- focus ---------- */
  void startFocus(int minutes, String project) {
    session = (project: project.trim().isEmpty ? 'work' : project.trim(), minutes: minutes.clamp(5, 180), start: DateTime.now());
    save();
  }

  bool get focusing => session != null && DateTime.now().isBefore(session!.start.add(Duration(minutes: session!.minutes)));
  bool get focusFinished => session != null && !focusing;

  /// Ends the session (early or on time) and logs the minutes. Returns the log.
  Future<FocusLog?> endFocus() async {
    final s = session;
    if (s == null) return null;
    session = null;
    final mins = min(s.minutes, DateTime.now().difference(s.start).inMinutes);
    FocusLog? log;
    if (mins >= 1) {
      log = FocusLog(s.project, mins, DateTime.now().millisecondsSinceEpoch);
      focus.add(log);
    }
    await save();
    return log;
  }

  Map<String, int> focusSince(DateTime from) {
    final out = <String, int>{};
    for (final f in focus.where((f) => !f.when.isBefore(from))) {
      out[f.project] = (out[f.project] ?? 0) + f.minutes;
    }
    return out;
  }

  /* ---------- for her brain ---------- */
  String summary([DateTime? now]) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final week = today.subtract(Duration(days: today.weekday - 1));
    final month = DateTime(n.year, n.month);
    String mins(int m) => m >= 60 ? '${m ~/ 60}h ${m % 60}m' : '${m}m';
    String fmap(Map<String, int> m) => m.isEmpty ? 'none' : m.entries.map((e) => '${e.key} ${mins(e.value)}').join(', ');
    final cats = byCategory(month);
    final recent = spends.reversed.take(6).map((s) => '${dayKey(s.when)} ${nu(s.amount)} ${s.cat}${s.what.isNotEmpty ? ' (${s.what})' : ''}').join('; ');
    final habitLines = habits.keys.map((h) => '$h: ${habits[h]!.contains(dayKey(n)) ? 'done today' : 'not yet today'}, streak ${streak(h, n)} days').join('; ');
    final s = session;
    final left = s == null ? 0 : s.start.add(Duration(minutes: s.minutes)).difference(n).inMinutes;
    return [
      '- Money: today ${nu(spentSince(today))}, this week ${nu(spentSince(week))}, this month ${nu(spentSince(month))}'
          '${budget > 0 ? ' of a ${nu(budget)} monthly budget (${(spentSince(month) / budget * 100).round()}%)' : ''}.'
          '${cats.isEmpty ? '' : ' This month by category: ${cats.entries.map((e) => '${e.key} ${nu(e.value)}').join(', ')}.'}'
          '${recent.isEmpty ? '' : ' Latest: $recent.'}',
      '- Habits: ${habitLines.isEmpty ? 'none tracked yet' : habitLines}.',
      '- Focus: today ${fmap(focusSince(today))}; this week ${fmap(focusSince(week))}.'
          '${s != null && focusing ? ' NOW in a focus session on "${s.project}" ($left min left): keep replies short and help him get back to work.' : ''}',
    ].join('\n');
  }
}
