// Hiro's memories, plan (tasks) and reminders, kept on the device.
// Numbers ("task 2") follow the order of the list getters, which is the same
// order Yura sees in her instructions.
import 'dart:math';
import 'settings.dart';
import 'util.dart';

String newId() => '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}';

class Memory {
  final String id, text;
  final int createdAt;
  Memory(this.id, this.text, this.createdAt);
  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'createdAt': createdAt};
  static Memory fromJson(Map<String, dynamic> j) => Memory(j['id'], j['text'], j['createdAt'] ?? 0);
}

class Task {
  final String id, text, date, time;
  bool done;
  String? doneDay;
  final int createdAt;
  Task({required this.id, required this.text, required this.date, this.time = '', this.done = false, this.doneDay, required this.createdAt});
  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'date': date, 'time': time, 'done': done, 'doneDay': doneDay, 'createdAt': createdAt};
  static Task fromJson(Map<String, dynamic> j) => Task(
      id: j['id'], text: j['text'], date: j['date'] ?? dayKey(), time: j['time'] ?? '',
      done: j['done'] ?? false, doneDay: j['doneDay'], createdAt: j['createdAt'] ?? 0);
}

class Reminder {
  final String id, text;
  final DateTime at;
  bool fired;
  Reminder({required this.id, required this.text, required this.at, this.fired = false});
  // Stable small number for the phone's alarm system.
  int get alarmId => id.hashCode & 0x7fffffff;
  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'at': at.millisecondsSinceEpoch, 'fired': fired};
  static Reminder fromJson(Map<String, dynamic> j) =>
      Reminder(id: j['id'], text: j['text'], at: DateTime.fromMillisecondsSinceEpoch(j['at']), fired: j['fired'] ?? false);
}

class Life {
  List<Memory> _memories = [];
  List<Task> _tasks = [];
  List<Reminder> _reminders = [];

  Future<void> load() async {
    _memories = (await Store.list('memories')).map(Memory.fromJson).toList();
    _tasks = (await Store.list('tasks')).map(Task.fromJson).toList();
    _reminders = (await Store.list('reminders')).map(Reminder.fromJson).toList();
    // Clear tasks finished on earlier days and old fired reminders.
    final today = dayKey();
    _tasks.removeWhere((t) => t.done && t.doneDay != null && t.doneDay!.compareTo(today) < 0);
    _reminders.removeWhere((r) => r.fired && r.at.isBefore(DateTime.now().subtract(const Duration(days: 7))));
    await _saveAll();
  }

  Future<void> _saveAll() async {
    await Store.saveList('memories', _memories.map((m) => m.toJson()).toList());
    await Store.saveList('tasks', _tasks.map((t) => t.toJson()).toList());
    await Store.saveList('reminders', _reminders.map((r) => r.toJson()).toList());
  }

  /* ---------- memories ---------- */
  List<Memory> get memories => [..._memories]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  static const memoryLimit = 300;
  bool get memoryFull => _memories.length >= memoryLimit;

  Future<Memory?> addMemory(String text) async {
    final t = text.trim();
    if (t.isEmpty || t.length > 240 || memoryFull) return null;
    if (_memories.any((m) => m.text.toLowerCase() == t.toLowerCase())) return null;
    final m = Memory(newId(), t, DateTime.now().millisecondsSinceEpoch);
    _memories.add(m);
    await _saveAll();
    return m;
  }

  Future<Memory?> forgetMemory(int n) async {
    final list = memories;
    if (n < 1 || n > list.length) return null;
    final m = list[n - 1];
    _memories.removeWhere((x) => x.id == m.id);
    await _saveAll();
    return m;
  }

  Future<void> forgetAll() async {
    _memories.clear();
    await _saveAll();
  }

  /* ---------- tasks ---------- */
  /// Open tasks first (by date, then time), then tasks done today.
  List<Task> get tasks {
    final today = dayKey();
    final open = _tasks.where((t) => !t.done).toList()
      ..sort((a, b) {
        final c = '${a.date} ${a.time.isEmpty ? '99' : a.time}'.compareTo('${b.date} ${b.time.isEmpty ? '99' : b.time}');
        return c != 0 ? c : a.createdAt.compareTo(b.createdAt);
      });
    final doneToday = _tasks.where((t) => t.done && t.doneDay == today).toList();
    return [...open, ...doneToday];
  }

  Future<Task?> addTask(String text, {String? date, String? time}) async {
    final t = text.trim();
    if (t.isEmpty || t.length > 200 || _tasks.where((x) => !x.done).length >= 100) return null;
    final task = Task(id: newId(), text: t, date: parseDay(date), time: parseTime(time), createdAt: DateTime.now().millisecondsSinceEpoch);
    _tasks.add(task);
    await _saveAll();
    return task;
  }

  Future<Task?> setDone(int n, {bool done = true}) async {
    final list = tasks;
    if (n < 1 || n > list.length) return null;
    return setDoneById(list[n - 1].id, done);
  }

  Future<Task?> setDoneById(String id, bool done) async {
    final t = _tasks.where((x) => x.id == id).firstOrNull;
    if (t == null) return null;
    t.done = done;
    t.doneDay = done ? dayKey() : null;
    await _saveAll();
    return t;
  }

  Future<Task?> removeTask(int n) async {
    final list = tasks;
    if (n < 1 || n > list.length) return null;
    final t = list[n - 1];
    await removeTaskById(t.id);
    return t;
  }

  Future<void> removeTaskById(String id) async {
    _tasks.removeWhere((x) => x.id == id);
    await _saveAll();
  }

  /* ---------- reminders ---------- */
  List<Reminder> get reminders => _reminders.where((r) => !r.fired).toList()..sort((a, b) => a.at.compareTo(b.at));

  Future<Reminder?> addReminder(DateTime at, String text) async {
    final t = text.trim();
    if (t.isEmpty || at.isBefore(DateTime.now().subtract(const Duration(minutes: 1))) || reminders.length >= 100) return null;
    final r = Reminder(id: newId(), text: t, at: at);
    _reminders.add(r);
    await _saveAll();
    return r;
  }

  Future<Reminder?> removeReminder(int n) async {
    final list = reminders;
    if (n < 1 || n > list.length) return null;
    final r = list[n - 1];
    await removeReminderById(r.id);
    return r;
  }

  Future<void> removeReminderById(String id) async {
    _reminders.removeWhere((x) => x.id == id);
    await _saveAll();
  }

  List<Reminder> due() => reminders.where((r) => !r.at.isAfter(DateTime.now())).toList();

  Future<void> markFired(Reminder r) async {
    r.fired = true;
    await _saveAll();
  }
}
