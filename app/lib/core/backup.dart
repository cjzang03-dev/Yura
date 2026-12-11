// Backup / Restore: everything Yura keeps on the phone (chats, reminders,
// money, habits, memories, places, settings) in one file, for a new phone.
// Never in it: her keys (they stay in the phone's vault) and the PIN.
import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';

const _never = {'pinHash', 'pinSalt'};

/// The backup file's contents, from what Yura stores ("yura.*").
Map<String, dynamic> makeBackup(Map<String, String> stored, {DateTime? now}) {
  final data = <String, String>{};
  for (final e in stored.entries) {
    if (!e.key.startsWith('yura.')) continue;
    var v = e.value;
    if (e.key == 'yura.settings') {
      try {
        final j = Map<String, dynamic>.from(jsonDecode(v) as Map)..removeWhere((k, _) => _never.contains(k) || k.toLowerCase().contains('key'));
        v = jsonEncode(j);
      } catch (_) {}
    }
    data[e.key] = v;
  }
  return {'app': 'yura', 'version': 1, 'made': (now ?? DateTime.now()).toIso8601String(), 'data': data};
}

/// What to put back from a backup file, or null if it isn't one. The PIN and
/// keys on this phone are kept.
Map<String, String>? readBackup(String text, {String? currentSettings}) {
  try {
    final j = jsonDecode(text);
    if (j is! Map || j['app'] != 'yura' || j['data'] is! Map) return null;
    final out = <String, String>{};
    for (final e in (j['data'] as Map).entries) {
      if ('${e.key}'.startsWith('yura.') && e.value is String) out['${e.key}'] = e.value as String;
    }
    final s = out['yura.settings'];
    if (s != null && currentSettings != null) {
      // Keep this phone's PIN.
      final mine = Map<String, dynamic>.from(jsonDecode(currentSettings) as Map);
      final theirs = Map<String, dynamic>.from(jsonDecode(s) as Map)..removeWhere((k, _) => _never.contains(k));
      for (final k in _never) {
        if (mine[k] != null) theirs[k] = mine[k];
      }
      out['yura.settings'] = jsonEncode(theirs);
    }
    return out;
  } catch (_) {
    return null;
  }
}

/// The backup file for this phone.
Future<Uint8List> backupBytes() async {
  final prefs = await SharedPreferences.getInstance();
  final stored = <String, String>{
    for (final k in prefs.getKeys())
      if (prefs.get(k) is String) k: prefs.getString(k)!,
  };
  return Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent(' ').convert(makeBackup(stored))));
}

/// Puts a backup back. Returns how many things were restored, or null if the
/// file isn't a Yura backup.
Future<int?> restoreBackup(Uint8List bytes) async {
  final prefs = await SharedPreferences.getInstance();
  final data = readBackup(utf8.decode(bytes, allowMalformed: true), currentSettings: prefs.getString('yura.settings'));
  if (data == null) return null;
  for (final e in data.entries) {
    await prefs.setString(e.key, e.value);
  }
  return data.length;
}
