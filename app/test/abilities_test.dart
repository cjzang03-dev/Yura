// Runs a full Yura reply (control line + action lines) through the abilities.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yura/core/abilities.dart';
import 'package:yura/core/launcher.dart';
import 'package:yura/core/life.dart';
import 'package:yura/core/persona.dart';
import 'package:yura/core/settings.dart';
import 'package:yura/core/device.dart';
import 'package:yura/core/extras.dart';

class FakeCtx implements AbilityContext {
  @override
  Future<String> draftMessage(String app, String who, String text) async => 'draft $app|$who|$text';
  @override
  Future<String> typeInChat(String text) async => 'typed $text';
  @override
  Future<String> draftCall(String who, String number) async => 'call $who|$number';
  String camera = '';
  String app = '';
  @override
  Future<String> appDo(String what) async {
    app = what;
    return '';
  }
  @override
  Future<String> cameraDo(String what) async => camera = what;
  @override
  final Settings settings = Settings();
  @override
  final Life life = Life();
  @override
  final Launcher launcher = Launcher();
  final scheduled = <Reminder>[];
  @override
  final Extras extras = Extras();
  @override
  final Device phone = Device();
  @override
  ({double? lat, double? lon}) get position => (lat: 27.47, lon: 89.64);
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
  final reels = <String>[];
  @override
  Future<String> reel(String cmd) async {
    reels.add(cmd);
    return 'ok';
  }

  final screens = <String>[];
  @override
  Future<String> screenDo(String what) async {
    screens.add(what);
    return '';
  }

  @override
  Future<int?> pickSong(String asked, List<String> names) async => null;

  final tasks = <String>[];
  @override
  Future<String> screenTask(String goal) async {
    tasks.add(goal);
    return '';
  }

  final songs = <String>[];
  @override
  Future<String> makeSong(String request) async {
    songs.add(request);
    return '';
  }

  final nets = <String>[];
  @override
  Future<String> network(String what, bool on) async {
    nets.add('$what=$on');
    return '';
  }
  String activity = '';
  @override
  void setActivity(String kind, {int step = 0, Duration length = const Duration(minutes: 20)}) => activity = '$kind $step';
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

  test('a message for someone is only written (sent after his yes)', () async {
    final ctx = FakeCtx();
    final r = parseReply("[[mode=normal; mood=neutral; place=room]]\n[[message send=whatsapp | Karma | I'll be late.]]\nOkay, writing to Karma.");
    expect(r.text, 'Okay, writing to Karma.');
    final notes = await runAbilities(r.actions, ctx);
    expect(notes.single.text, "draft whatsapp|Karma|I'll be late.");
  });

  test('her brain can really close the camera', () async {
    final ctx = FakeCtx();
    final r = parseReply('[[mode=normal; mood=neutral; place=room]]\n[[camera do=close]]\nOkay, camera off.');
    expect(r.text, 'Okay, camera off.');
    await runAbilities(r.actions, ctx);
    expect(ctx.camera, 'close');
  });

  test('free talk and swearing switch by voice and are saved', () async {
    final ctx = FakeCtx();
    expect(ctx.settings.freeTalk, isTrue);
    await runAbilities(parseReply('[[set swear=off]]\nFine, clean words only.').actions, ctx);
    expect(ctx.settings.swearing, isFalse);
    await runAbilities(parseReply('[[set free=off]]\nOkay, polite me.').actions, ctx);
    expect(ctx.settings.freeTalk, isFalse);
    final back = Settings()..fromJson(ctx.settings.toJson());
    expect([back.freeTalk, back.swearing], [false, false]);
  });

  test('her brain can switch back and close apps', () async {
    final ctx = FakeCtx();
    await runAbilities(parseReply('[[app do=close Instagram]]\nClosing it.').actions, ctx);
    expect(ctx.app, 'close instagram');
  });

  test('unknown or broken actions are ignored safely', () async {
    final ctx = FakeCtx();
    final r = parseReply('[[mode=normal; mood=neutral; place=room]]\n[[delete everything=now]]\n[[set roast=extreme]]\n[[task done=99]]\nOkay!');
    final notes = await runAbilities(r.actions, ctx);
    expect(ctx.settings.roast, 'medium');
    expect(r.text, 'Okay!');
    expect(notes.every((n) => n.text.isNotEmpty), isTrue);
  });

  test('notebook, Dzongkha words and places', () async {
    final ctx = FakeCtx();
    final r = parseReply('''[[mode=normal; mood=happy; place=room]]
[[note add=Sell momo kits online | business]]
[[word add=Kuzuzangpo la | Hello (polite)]]
[[place save=Home]]
[[place remind=Home | water the plants]]
[[place remind=Moon | impossible]]
Saved!''');
    final notes = await runAbilities(r.actions, ctx);
    expect(ctx.extras.notes.single.tag, 'business');
    expect(ctx.extras.words.single.en, 'Hello (polite)');
    expect(ctx.extras.places.single.name, 'Home');
    expect(ctx.extras.placeReminders.single.text, 'water the plants');
    expect(notes.last.text, contains("don't know"));
    expect(ctx.extras.nearest(27.4705, 89.6402)?.name, 'Home'); // ~50 m away
    expect(ctx.extras.nearest(27.50, 89.64), isNull); // ~3 km away
    final due = await ctx.extras.arrived('home');
    expect(due.single.text, 'water the plants');
    expect(ctx.extras.placeReminders, isEmpty);
  });

  test('money, habits and focus by voice', () async {
    final ctx = FakeCtx();
    final r = parseReply('''[[mode=normal; mood=happy; place=room]]
[[spend add=350 | food | lunch at the office]]
[[habit done=water]]
[[focus start=45 | pitch deck]]
Logged it, Boss!''');
    final notes = await runAbilities(r.actions, ctx);
    expect(ctx.extras.tracker.spends.single.amount, 350);
    expect(ctx.extras.tracker.streak('water'), 1);
    expect(ctx.extras.tracker.session!.minutes, 45);
    expect(ctx.activity, 'work 0');
    expect(ctx.scheduled, hasLength(1)); // "focus done" reminder
    expect(notes.map((n) => n.text).join(' '), contains('Nu 350'));
  });

  test('she remembers what Hiro means by his own words', () async {
    final ctx = FakeCtx();
    final r = parseReply('''[[mode=normal; mood=happy; place=room]]
[[meaning add=close the light | turn off the torch]]
Sorry! Torch off.''');
    await runAbilities(r.actions, ctx);
    expect(ctx.extras.meanings.single.en, 'turn off the torch');
  });

  test('music: plays in his music app, or finds it on YouTube', () async {
    final ctx = FakeCtx();
    final r = parseReply('''[[mode=normal; mood=happy; place=room]]
[[music play=lofi for studying]]
[[set music=spotify]]
Here you go!''');
    final notes = await runAbilities(r.actions, ctx);
    // No music app in tests, so she falls back to a YouTube search.
    expect(notes.first.url, contains('youtube.com/results?search_query=lofi'));
    expect(ctx.settings.musicApp, 'spotify');
    for (final q in ['some music', 'music', 'anything', 'my songs', 'something']) {
      expect(anySong(q), isTrue, reason: q);
    }
    for (final q in ['Coldplay', 'lofi for studying', 'perfect by ed sheeran']) {
      expect(anySong(q), isFalse, reason: q);
    }
  });
}
