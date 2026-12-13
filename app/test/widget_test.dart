import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/real_voice.dart';
import 'package:yura/core/scenes.dart';
import 'package:yura/core/occasions.dart';
import 'package:yura/app_state.dart';
import 'package:yura/core/settings.dart';
import 'package:yura/core/device.dart';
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
    // Actions are made as sounds, never read out as words.
    expect(speakable('*yawns* Morning, Hiro.'), 'Hwaaah… Morning, Hiro.');
    expect(speakable('Fine. *crosses arms* I will help.'), 'Fine. Humph. I will help.');
    expect(speakable('(giggles) You are silly.'), 'Hehe. You are silly.');
    expect(speakable('*smiles softly* Welcome back.'), 'Welcome back.');
    expect(speakable('[sighs] Okay.'), 'Haah… Okay.');
    expect(speakable('That was *really* good (about 5 km away).'), 'That was really good (about 5 km away).');
    expect(speakable('**Note**: done'), 'Note: done');
  });

  test('demo brain answers a few things', () {
    expect(demoReply('roast me', 'currently in: her room.'), contains('mode=roast'));
    expect(demoReply('remind me in 1 minute to drink water', ''), contains('[[remind at=in 1 minute | drink water]]'));
  });

  test('offline helper handles simple things', () {
    const ctx = "RIGHT NOW\n- Time: Sunday, November 29, 4:05 PM. Today is 2026-11-29.\n- Hiro is in: Paro, Bhutan (from his phone's location).\n- You are currently in: her room. Places\n\nHIRO'S PLAN (tasks)\n1. [open] Finish pitch (2026-11-29 10:00)\n2. [done] Gym (2026-11-29)\n\nUPCOMING REMINDERS\n(none)";
    expect(offlineReply('open youtube', ctx), contains('[[open app=youtube]]'));
    expect(offlineReply('remind me at 5pm to call mom', ctx), contains('[[remind at=today 5pm | call mom]]'));
    expect(offlineReply("what's on my plan", ctx), contains('- Finish pitch'));
    expect(offlineReply("what's on my plan", ctx), isNot(contains('Gym')));
    expect(offlineReply('where am I', ctx), contains('Paro, Bhutan'));
    expect(offlineReply('what time is it', ctx), contains('4:05 PM'));
    expect(offlineReply('tell me a joke', ctx), contains("I'm offline"));
  });

  test('gemini turns start with Hiro and alternate', () {
    final t = geminiTurns([(role: 'yura', text: 'Hi!'), (role: 'hiro', text: 'hey'), (role: 'yura', text: 'a'), (role: 'yura', text: 'b'), (role: 'hiro', text: 'ok')]);
    expect(t.map((x) => x['role']).toList(), ['user', 'model', 'user']);
    expect(t[1]['parts'][0]['text'], 'a\nb');
  });

  test('gemini request builds for flash and pro models', () {
    for (final m in ['gemini-2.5-flash', 'gemini-2.5-pro']) {
      final b = geminiBody(m, (stable: 's', context: 'c'), [(role: 'hiro', text: 'hi')]);
      expect(b['contents'], isNotEmpty);
      expect(b['generationConfig'].containsKey('thinkingConfig'), m.contains('flash'));
    }
  });

  test('picks the newest flash model', () {
    expect(pickGeminiModel(['gemini-2.5-pro', 'gemini-2.5-flash', 'gemini-3.1-pro-preview', 'gemini-3-flash-preview', 'gemini-3.1-flash-lite-preview', 'gemini-2.5-flash-preview-tts']), 'gemini-2.5-flash');
    expect(pickGeminiModel(['gemini-3-flash', 'gemini-2.5-flash', 'gemini-3.1-flash-preview']), 'gemini-3-flash'); // stable beats preview
    expect(pickGeminiModel(['gemini-2.5-pro']), 'gemini-2.5-pro');
    expect(pickGeminiModel([]), null);
  });

  test('real voice request and wav header', () {
    final b = speechBody('Hi Hiro', 'Leda', 'happy');
    expect(b['generationConfig']['speechConfig']['voiceConfig']['prebuiltVoiceConfig']['voiceName'], 'Leda');
    expect(b['contents'][0]['parts'][0]['text'], 'Hi Hiro'); // only her words are read
    expect(b['systemInstruction']['parts'][0]['text'], contains('happy'));
    expect(speechBody('Hi', 'Leda', 'happy', withStyle: false).containsKey('systemInstruction'), isFalse);
    final wav = pcmToWav(Uint8List(4800));
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(wav.length, 4844);
    expect(pickSpeechModel(['gemini-2.5-pro-preview-tts', 'gemini-2.5-flash-preview-tts', 'gemini-3-flash']), 'gemini-2.5-flash-preview-tts');
  });

  test('open requests are understood and odd action lines still work', () {
    expect(openRequest('open YouTube'), 'youtube');
    expect(openRequest('Yura, please open my TikTok app.'), 'tiktok');
    expect(openRequest('can you launch the calculator for me'), 'calculator');
    expect(openRequest('open up and tell me how you feel about life today'), isNull);
    expect(openRequest('I want to open a shop'), isNull);
    final r = parseReply('```\n[[mode=normal; mood=happy; place=room]]\n[[open_app: Instagram]]\n```\nOpening Instagram!');
    expect(r.actions.single.id, 'open app');
    expect(r.actions.single.value, 'Instagram');
    expect(r.text, 'Opening Instagram!');
  });

  test('every scene has a picture and her clothes match', () {
    for (final h in List.generate(24, (i) => i)) {
      expect(yuraPics.containsKey(dayScene(DateTime(2026, 12, 8, h, 10))), isTrue, reason: 'hour $h');
    }
    expect(dayScene(DateTime(2026, 12, 8, 10)), startsWith('work_'));
    expect(dayScene(DateTime(2026, 12, 8, 20)), startsWith('cook_'));
    expect(dayScene(DateTime(2026, 12, 12, 10)), startsWith('home_')); // Saturday: a slow morning at home
  });

  test('dark mode follows the clock on auto', () {
    expect(darkFor('auto', DateTime(2026, 12, 8, 20)), isTrue);
    expect(darkFor('auto', DateTime(2026, 12, 8, 6)), isTrue);
    expect(darkFor('auto', DateTime(2026, 12, 8, 12)), isFalse);
    expect(darkFor('dark', DateTime(2026, 12, 8, 12)), isTrue);
    expect(darkFor('light', DateTime(2026, 12, 8, 22)), isFalse);
  });

  test('she hears her name (even a little wrong) but not other words', () {
    for (final t in ['Hey Yura', 'yura open youtube', 'hey eura', 'ok Yoora', 'hey you ra']) {
      expect(saysName(t), isTrue, reason: t);
    }
    expect(afterName('hey yura hide'), 'hide');
    expect(afterName('Yura, come back.'), 'come back');
    expect(afterName('hey eura'), '');
    for (final t in ['good morning yura', 'Good afternoon, Yura!', 'good evening eura', 'goodnight yura', 'thank you yura']) {
      expect(saysName(t), isTrue, reason: t);
      expect(beforeName(t), isNotEmpty, reason: t);
    }
    expect(beforeName('hey yura'), '');
    expect(beforeName('Yura, open YouTube'), '');
    for (final t in ['you are a good friend', 'the future is bright', 'hey there', 'euros and dollars', 'hey laura', 'hey aura', 'hi yuri', 'okay euro']) {
      expect(saysName(t), isFalse, reason: t);
    }
  });

  test('her name is fixed and speech is split into short pieces', () {
    expect(fixName('eura what time is it'), startsWith('Yura, '));
    expect(fixName('hey euro, open youtube'), startsWith('Yura, '));
    final parts = splitForSpeech('Good morning, Boss! It is sunny today. Take your jacket anyway, it gets cold later.');
    expect(parts.first, 'Good morning, Boss!');
    expect(parts.length, 2);
  });

  test('kira on special days', () {
    expect(wearsKira('auto', DateTime(2026, 12, 17)), isTrue);
    expect(wearsKira('auto', DateTime(2026, 12, 18)), isFalse);
    expect(wearsKira('kira', DateTime(2026, 12, 18)), isTrue);
    expect(wearsKira('usual', DateTime(2026, 12, 17)), isFalse);
    expect(occasionOn(DateTime(2027, 2, 21)), contains('King'));
  });

  test('she sleeps, wears kira, cooks and talks from where she is', () {
    final morning = DateTime(2026, 12, 8, 8), night = DateTime(2026, 12, 8, 23);
    String scene({DateTime? at, bool sleeping = false, bool pajamas = false, bool kira = false, bool speaking = false, bool listening = false, String mode = 'friend', Activity? a}) =>
        chooseScene(now: at ?? morning, sleeping: sleeping, pajamas: pajamas, kira: kira, speaking: speaking, listening: listening, mode: mode, activity: a ?? Activity());
    expect(scene(sleeping: true, kira: true), 'day_sleeping');
    expect(scene(at: night, sleeping: true), 'night_sleeping');
    expect(scene(at: night, pajamas: true, speaking: true), 'night_waking');
    expect(scene(kira: true, speaking: true), 'special_kira');
    expect(scene(mode: 'business'), 'work_typing');
    expect(scene(), 'home_tea');
    expect(scene(speaking: true), 'home_talk'); // turns to him on the sofa
    expect(scene(listening: true), 'home_listen');
    String pose({bool listening = false, bool thinking = false, bool missed = false, bool speaking = false, Activity? a}) =>
        chooseScene(now: morning, sleeping: false, pajamas: false, kira: false, speaking: speaking, listening: listening, thinking: thinking, missed: missed, mode: 'friend', activity: a ?? Activity());
    expect(pose(thinking: true), 'work_thinking'); // walks to her desk, pen to her lips
    expect(pose(missed: true, speaking: true), 'home_listen'); // "hm?"
    expect(pose(listening: true, speaking: true), 'home_listen');
    expect(scene(mode: 'business', speaking: true), 'home_talk'); // talks with him on the sofa
    expect(scene(mode: 'business'), 'work_typing'); // then back to her desk
    // One place for the whole talk: never the desk or the table in the middle.
    final noon = DateTime(2026, 12, 8, 13); // eating noodles
    String at(DateTime t, {bool l = false, bool th = false, bool sp = false, bool ch = false, bool desk = false, Activity? a}) => chooseScene(
        now: t, sleeping: false, pajamas: false, kira: false, speaking: sp, listening: l, thinking: th, chatting: ch, atDesk: desk, mode: 'friend', activity: a ?? Activity());
    expect(at(noon), 'home_noodles');
    expect([at(noon, l: true), at(noon, th: true), at(noon, sp: true, desk: true), at(noon, ch: true, desk: true)], ['home_listen', 'work_thinking', 'work_talk', 'work_talk']);
    expect([at(noon, sp: true), at(noon, ch: true)], ['home_talk', 'home_talk']); // quick answers from the sofa
    expect(yuraClips['home_listen>work_thinking'], isNotNull);
    expect(yuraClips['work_thinking>work_talk'], isNotNull);
    expect(at(noon, l: true, desk: true), 'work_listen'); // the next question: still at her desk
    expect(yuraClips['work_talk>work_listen'], isNotNull);
    final dinner = DateTime(2026, 12, 8, 19, 10); // cooking
    expect({at(dinner, l: true), at(dinner, sp: true), at(dinner, ch: true)}, {'cook_talk'});
    expect(at(dinner, th: true), 'cook_tasting');
    Activity act(String k, [int step = 0]) => Activity()
      ..kind = k
      ..step = step
      ..until = DateTime.now().add(const Duration(minutes: 5));
    expect(scene(a: act('cooking', 1)), 'cook_chopping');
    expect(scene(a: act('cooking', 1), speaking: true), 'cook_talk'); // apron on, lips move
    expect(scene(a: act('music')), 'home_music');
    expect(pose(a: act('cooking', 2), thinking: true), 'cook_tasting');
    expect(pose(a: act('cooking', 2), listening: true), 'cook_talk'); // apron stays on
    expect(scene(a: act('welcome')), 'home_door');
    expect(scene(a: act('news')), 'home_phone');
    for (final id in yuraPics.keys) {
      expect(outfitText(id), isNot(contains('cardigan')), reason: id);
    }
    expect(yuraPics.values.where((p) => p.mouth).map((p) => p.id), ['cook_talk']);
  });

  test('special days decorate her room', () {
    expect(festiveOn(DateTime(2026, 12, 25))?.kind, 'christmas');
    expect(festiveOn(DateTime(2026, 12, 17))?.kind, 'bhutan');
    expect(festiveOn(DateTime(2026, 12, 31))?.kind, 'newyear');
    expect(festiveOn(DateTime(2027, 1, 1))?.name, contains("Yura's own birthday"));
    expect(festiveOn(DateTime(2027, 2, 7))?.kind, 'losar');
    expect(wearsKira('auto', DateTime(2027, 2, 7)), isTrue); // kira for Losar
    expect(wearsKira('auto', DateTime(2026, 12, 25)), isFalse); // not for Christmas
    expect(festiveOn(DateTime(2027, 10, 10))?.kind, 'dashain');
    expect(festiveOn(DateTime(2027, 6, 5), birthday: '06-05')?.name, "Hiro's birthday");
    expect(festiveOn(DateTime(2027, 6, 6), birthday: '06-05'), isNull);
    expect(fireworksAt(DateTime(2026, 12, 31, 23, 59)), isTrue);
    expect(fireworksAt(DateTime(2027, 1, 1, 0, 30)), isTrue);
    expect(fireworksAt(DateTime(2026, 12, 31, 12)), isFalse);
  });

  test('festival dates she looked up are read and used', () {
    const reply = '2028-01-27 | Losar\n2028-01-28 | Losar holiday\n**2028-09-28 | Thimphu Tshechu**\n2028-09-30 | Blessed Rainy Day\n2028-10-28 | Dashain\n2027-02-07 | Losar\n2028-12-17 | National Day';
    final got = parseFestivalDates(reply, 2028);
    expect(got, {
      '2028-01-27': 'Losar (New Year)',
      '2028-01-28': 'Losar (New Year)',
      '2028-09-28': 'Thimphu Tshechu',
      '2028-09-30': 'Blessed Rainy Day',
      '2028-10-28': 'Dashain',
    });
    learnedDays.addAll(got);
    expect(festiveOn(DateTime(2028, 1, 27))?.kind, 'losar');
    expect(wearsKira('auto', DateTime(2028, 1, 27)), isTrue);
    expect(festiveOn(DateTime(2028, 10, 28))?.kind, 'dashain');
    expect(wearsKira('auto', DateTime(2028, 10, 28)), isFalse);
    learnedDays.clear();
  });

  test('hoodie at home time, the whole talk on the sofa', () {
    expect(hoodieTime(DateTime(2026, 12, 8, 18)), isTrue); // Tuesday evening
    expect(hoodieTime(DateTime(2026, 12, 8, 11)), isFalse); // Tuesday, work time
    expect(hoodieTime(DateTime(2026, 12, 12, 11)), isTrue); // Saturday
    expect(hoodieTime(DateTime(2026, 12, 8, 23)), isFalse); // in bed
    String at(DateTime t, {bool l = false, bool th = false, bool sp = false, bool desk = false, String mode = 'friend', Activity? a}) => chooseScene(
        now: t, sleeping: false, pajamas: false, kira: false, speaking: sp, listening: l, thinking: th, atDesk: desk, hoodie: hoodieTime(t), mode: mode, activity: a ?? Activity());
    final eve = DateTime(2026, 12, 8, 17, 40), sat = DateTime(2026, 12, 12, 10);
    expect(yuraPics[at(eve)]!.id, startsWith('hoodie_'));
    expect([at(eve, l: true), at(eve, th: true), at(eve, sp: true, desk: true), at(eve, l: true, desk: true)], ['hoodie_listen', 'hoodie_think', 'hoodie_talk', 'hoodie_listen']);
    expect(at(sat), startsWith('hoodie_'));
    expect(at(eve, a: Activity()
      ..kind = 'music'
      ..until = DateTime.now().add(const Duration(minutes: 5))), 'hoodie_music'); // headphones in her hoodie
    expect(at(DateTime(2026, 12, 8, 19, 30)), startsWith('cook_')); // apron in the kitchen
    expect(at(eve, mode: 'business'), 'work_typing'); // working: sweater at her desk
    expect(at(DateTime(2026, 12, 8, 11), l: true), 'home_listen'); // work time: sweater
    for (final id in yuraPics.keys.where((k) => k.startsWith('hoodie_'))) {
      expect(outfitText(id), contains('hoodie'));
    }
  });

  test('bedtime is 10:30 pm to 7 am', () {
    expect(bedtimeAt(DateTime(2026, 12, 8, 22, 29)), isFalse);
    expect(bedtimeAt(DateTime(2026, 12, 8, 22, 30)), isTrue);
    expect(bedtimeAt(DateTime(2026, 12, 9, 6, 59)), isTrue);
    expect(bedtimeAt(DateTime(2026, 12, 9, 7)), isFalse);
  });

  test('goodnight words put her to sleep', () {
    for (final t in ['Goodnight Yura', 'good night', 'Yura, rest now', 'go to sleep', 'time to sleep']) {
      expect(YuraState.sleepWords.hasMatch(t), isTrue, reason: t);
    }
    expect(YuraState.sleepWords.hasMatch('what a good day'), isFalse);
  });

  test('tiny Yura knows kinds of apps', () {
    expect(appKind('com.bbk.launcher2', 'com.bbk.launcher2'), 'home');
    expect(appKind('com.whatsapp', null), 'private');
    expect(appKind('com.google.android.youtube', null), 'video');
    expect(appKind('com.zhiliaoapp.musically', null), 'social');
    expect(appKind('com.instagram.android', null), 'social');
    expect(appKind('com.android.settings', null), 'private');
    expect(appKind('com.king.candycrush', null), 'other');
    expect(appKind('com.android.chrome', null), 'browser');
    expect(appKind('com.google.android.googlequicksearchbox', null), 'browser');
    expect(appKind('com.facebook.orca', null), 'private');
  });

  test('voice messages: what she heard is read from the reply', () {
    final r = parseReply('[[heard: Yura, what time is it]]\n[[mode=normal; mood=happy; place=room]]\nIt is 3 pm!');
    expect(r.heard, 'Yura, what time is it');
    expect(r.text, 'It is 3 pm!');
    expect(r.mode, 'normal');
    final b = geminiBody('gemini-2.5-flash', (stable: 's', context: 'c'), [(role: 'hiro', text: '🎤 …')], audio: Uint8List.fromList([1, 2, 3]));
    final parts = (b['contents'] as List).last['parts'] as List;
    expect(parts[1]['inlineData']['mimeType'], 'audio/wav');
  });

  test('going out: coat in the cold months, sweater in summer', () {
    expect(outsideOutfit(DateTime(2026, 12, 12)), 'assets/yura/coat_stand_cut.webp');
    expect(outsideOutfit(DateTime(2027, 3, 1)), 'assets/yura/coat_stand_cut.webp');
    expect(outsideOutfit(DateTime(2027, 7, 1)), 'assets/yura/stand_cut.webp');
  });

  testWidgets('always purple and dark; mood colours only while she talks', (t) async {
    final s = YuraState()..settings = Settings();
    s.settings.fromJson({'glow': 'blue', 'theme': 'light'}); // an old save
    expect(s.dark, isTrue);
    expect(s.settings.glow, 'purple');
    expect(s.glow, glowColors['purple']);
    expect(s.moodGlow, s.glow); // quiet: her mode colour
    expect(moodColors.keys, containsAll(['happy', 'laugh', 'tease', 'gentle', 'serious', 'thinking', 'sleepy']));
  });
}
