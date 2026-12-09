// Every picture the app asks for must really be in the app.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/scenes.dart';

void main() {
  test('all fixed picture paths in the code exist', () {
    final missing = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final m in RegExp(r"'(assets/[^'$]+\.(?:webp|png|jpg|wav))'").allMatches(f.readAsStringSync())) {
        if (!File(m.group(1)!).existsSync()) missing.add('${f.path}: ${m.group(1)}');
      }
    }
    expect(missing, isEmpty);
  });

  test('every scene and tiny Yura pose has its picture', () {
    for (final id in yuraPics.keys) {
      expect(File('assets/yura/$id.webp').existsSync(), isTrue, reason: id);
      expect(File('assets/yura/${id}_cut.webp').existsSync(), isTrue, reason: '${id}_cut');
    }
    for (final o in ['winter', 'spring', 'summer', 'autumn', 'night']) {
      for (final p in ['wave', 'sit', 'crouch', 'jump', 'fall', 'angry', 'dance', 'weather']) {
        expect(File('assets/tiny/${o}_$p.webp').existsSync(), isTrue, reason: '${o}_$p');
      }
    }
  });
}
