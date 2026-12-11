import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/backup.dart';

void main() {
  test('backup keeps her data but never the PIN or keys', () {
    final stored = {
      'yura.chat': '[{"role":"hiro","text":"hi"}]',
      'yura.settings': jsonEncode({'city': 'Thimphu', 'pinHash': 'abc', 'pinSalt': 'x', 'wakeWord': true}),
      'other.app': 'not ours',
    };
    final b = makeBackup(stored, now: DateTime(2026, 12, 11));
    expect(b['app'], 'yura');
    final data = b['data'] as Map;
    expect(data.containsKey('other.app'), isFalse);
    expect(data['yura.chat'], contains('hi'));
    final settings = jsonDecode(data['yura.settings'] as String) as Map;
    expect(settings['city'], 'Thimphu');
    expect(settings['wakeWord'], true);
    expect(settings.containsKey('pinHash'), isFalse);
    expect(settings.containsKey('pinSalt'), isFalse);

    // Restoring on a phone with its own PIN keeps that PIN.
    final back = readBackup(jsonEncode(b), currentSettings: jsonEncode({'pinHash': 'mine', 'pinSalt': 'y'}))!;
    expect(back['yura.chat'], stored['yura.chat']);
    final restored = jsonDecode(back['yura.settings']!) as Map;
    expect(restored['city'], 'Thimphu');
    expect(restored['pinHash'], 'mine');
    expect(readBackup('not json'), isNull);
    expect(readBackup(jsonEncode({'app': 'other', 'data': {}})), isNull);
  });
}
