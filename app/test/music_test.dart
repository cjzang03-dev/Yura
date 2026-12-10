import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/abilities.dart';

void main() {
  test('play requests go straight to music, without the brain', () {
    expect(playRequest('play coldplay'), 'coldplay');
    expect(playRequest('play some music'), 'some music');
    expect(playRequest('play music'), 'music');
    expect(playRequest('can you play lofi for studying for me'), 'lofi for studying');
    expect(playRequest('please play perfect by ed sheeran'), 'perfect by ed sheeran');
    expect(playRequest('put on bhutanese songs'), 'bhutanese songs');
    expect(anySong('some music'), isTrue);
    expect(anySong('music'), isTrue);
    // not music
    expect(playRequest('play a game with me'), isNull);
    expect(playRequest('play rock paper scissors'), isNull);
    expect(playRequest('play the video'), isNull);
    expect(playRequest('play it'), isNull);
    expect(playRequest('what should i play'), isNull);
    expect(playRequest('i like to play football'), isNull);
  });
}
