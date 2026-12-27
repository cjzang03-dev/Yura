import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/life.dart';
import 'package:yura/core/persona.dart';
import 'package:yura/core/settings.dart';
import 'package:yura/core/world.dart';

void main() {
  String stable(String topics) => buildPersona(
        settings: Settings(),
        mode: 'normal',
        life: Life(),
        device: 'phone',
        topics: topics,
        scene: SceneInfo(place: 'room', time: 'day', season: 'winter', visitable: places.keys.take(3).toList(), weather: Weather()),
      ).stable;

  test('she only gets the instructions this talk needs (smaller, more free answers)', () {
    final chat = stable('hey yura how are you');
    expect(chat, isNot(contains('COOKING HELPER')));
    expect(chat, isNot(contains('MONEY, HABITS AND FOCUS')));
    expect(chat, contains('MUSIC')); // always there
    expect(stable('how do i cook momos'), contains('[[cook step=')); // her cooking steps come with a cooking talk
    expect(stable('how do i cook ema datshi'), contains('COOKING HELPER'));
    expect(stable('i spent 300 on lunch'), contains('MONEY, HABITS AND FOCUS'));
    expect(stable('what is the news today'), contains('NEWS AND RESEARCH'));
    expect(stable('write a caption for my insta post'), contains('SOCIAL MEDIA HELPER'));
    expect(stable(''), contains('COOKING HELPER')); // unknown talk: everything
    expect(chat, contains('FREE TALK (this is who you are, always)')); // her personality, no switch
    expect(chat, contains('You swear freely')); // swearing too, by the situation
    expect(chat.length, lessThan(stable('').length - 3000));
  });
}
