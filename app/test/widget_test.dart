import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/persona.dart';
import 'package:yura/core/util.dart';
import 'package:yura/core/brain.dart';

void main() {
  test('reply control and action lines are hidden and parsed', () {
    final r = parseReply('[[mode=roast; mood=laugh; place=garden]]\n[[set speed=slower]]\n[[remind at=in 5 minutes | Drink water]]\nHello Hiro!');
    expect(r.text, 'Hello Hiro!');
    expect(r.mode, 'roast');
    expect(r.mood, 'laugh');
    expect(r.place, 'garden');
    expect(r.actions.map((a) => a.id), ['set speed', 'remind at']);
    expect(r.actions[1].value, 'in 5 minutes | Drink water');
  });

  test('times and days are understood', () {
    expect(parseTime('5pm'), '17:00');
    expect(parseTime('5:30 am'), '05:30');
    expect(parseTime('17:05'), '17:05');
    expect(parseTime('nonsense'), '');
    expect(parseDay('2026-12-01'), '2026-12-01');
    final in10 = parseWhen('in 10 minutes')!;
    expect(in10.difference(DateTime.now()).inMinutes, inInclusiveRange(9, 10));
    final at = parseWhen('2026-12-01 17:00')!;
    expect([at.year, at.month, at.day, at.hour, at.minute], [2026, 12, 1, 17, 0]);
    expect(parseWhen('tomorrow 9:30')!.hour, 9);
  });

  test('sounds are said properly and markdown is not read aloud', () {
    expect(pronounce(speakable('Hmph, **fine**. Hir0~')), 'humph, fine. Hiro');
    expect(speakable('- one\n- two'), 'one two');
  });

  test('demo brain answers a few things', () {
    expect(demoReply('roast me', 'currently in: her room.'), contains('mode=roast'));
    expect(demoReply('remind me in 1 minute to drink water', ''), contains('[[remind at=in 1 minute | drink water]]'));
  });
}
