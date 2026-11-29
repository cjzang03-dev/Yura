// Runs a full Yura reply (control line + action lines) through the abilities.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yura/core/abilities.dart';
import 'package:yura/core/launcher.dart';
import 'package:yura/core/life.dart';
import 'package:yura/core/persona.dart';
import 'package:yura/core/settings.dart';

class FakeCtx implements AbilityContext {
  @override
  final Settings settings = Settings();
  @override
  final Life life = Life();
  @override
  final Launcher launcher = Launcher();
  final scheduled = <Reminder>[];
  @override
  Future<void> saveSettings() async {}
  @override
  Future<void> refreshWeather() async {}
  @override
  void nextVoice() {}
  @override
  void onLifeChanged() {}
  @override
  Future<void> scheduleReminder(Reminder r) async => scheduled.add(r);
  @override
  Future<void> cancelReminder(Reminder r) async {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a reply with many actions does them all', () async {
    final ctx = FakeCtx();
    final raw = '''[[mode=business; mood=happy; place=room]]
[[memory add=Hiro's best friend is Karma]]
[[task add=Finish the pitch deck]]
[[remind at=in 10 minutes | drink water]]
[[set speed=slower]]
[[set roast=nomercy]]
[[set voice=next]]
[[set realvoice=off]]
[[rule add=Call me Boss on Mondays]]
[[wish add=Read my notifications]]
[[contact add=Karma | +97517123456]]
[[open youtube=lofi music]]
Done, Boss! All set.''';
    final r = parseReply(raw);
    expect(r.mode, 'business');
    expect(r.text, 'Done, Boss! All set.');
    final notes = await runAbilities(r.actions, ctx);
    expect(ctx.life.memories.single.text, contains('Karma'));
    expect(ctx.life.tasks.single.text, 'Finish the pitch deck');
    expect(ctx.life.reminders, hasLength(1));
    expect(ctx.scheduled, hasLength(1));
    expect(ctx.settings.rate, lessThan(1.0));
    expect(ctx.settings.roast, 'nomercy');
    expect(ctx.settings.realVoiceName, isNot('Leda'));
    expect(ctx.settings.realVoice, isFalse);
    expect(ctx.settings.rules, hasLength(1));
    expect(ctx.settings.wishlist, hasLength(1));
    expect(ctx.settings.contacts.single.name, 'Karma');
    expect(notes.where((n) => n.url != null && n.url!.contains('youtube')), isNotEmpty);
    expect(notes.length, greaterThanOrEqualTo(10));
  });

  test('unknown or broken actions are ignored safely', () async {
    final ctx = FakeCtx();
    final r = parseReply('[[mode=normal; mood=neutral; place=room]]\n[[delete everything=now]]\n[[set roast=extreme]]\n[[task done=99]]\nOkay!');
    final notes = await runAbilities(r.actions, ctx);
    expect(ctx.settings.roast, 'medium');
    expect(r.text, 'Okay!');
    expect(notes.every((n) => n.text.isNotEmpty), isTrue);
  });
}
