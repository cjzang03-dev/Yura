import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/voice_cache.dart';

void main() {
  test('short lines are kept and reused, the oldest go first', () async {
    final dir = await Directory.systemTemp.createTemp('vc');
    final c = VoiceCache(() async => dir, maxFiles: 2);
    final wav = Uint8List.fromList(List.filled(200, 7));
    expect(await c.get('leda', 'happy', 'Next!'), isNull);
    await c.put('leda', 'happy', 'Next!', wav);
    expect(await c.get('leda', 'happy', 'next!'), wav);
    expect(await c.get('leda', 'sad', 'Next!'), isNull); // another mood sounds different
    await c.put('leda', 'happy', 'Torch on', wav);
    await Future.delayed(const Duration(milliseconds: 20));
    await c.put('leda', 'happy', 'Paused', wav);
    expect(dir.listSync().length, 2);
    final long = 'x' * 200;
    await c.put('leda', 'happy', long, wav);
    expect(await c.get('leda', 'happy', long), isNull); // long replies aren't kept
    await dir.delete(recursive: true);
  });
}
