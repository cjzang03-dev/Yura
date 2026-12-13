import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/voice_id.dart';

void main() {
  test('his voice is his key for a few minutes after she heard him', () {
    final v = VoiceId();
    v.lastHim = DateTime.now();
    expect(v.heardHimLately, isFalse); // not learned yet: never
    v.saved = [1.0, 0.0];
    expect(v.heardHimLately, isTrue);
    v.lastHim = DateTime.now().subtract(const Duration(minutes: 4));
    expect(v.heardHimLately, isFalse);
  });
}
