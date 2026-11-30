import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/real_voice.dart';
import 'package:yura/ui/poses.dart';
import 'package:yura/core/occasions.dart';
import 'package:yura/app_state.dart';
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

  test('full-body pictures are centred on her', () {
    // A wide picture on a tall phone: the middle of the picture is shown when she's in the middle.
    expect(alignFor(0.5, 1672, 941, 390, 844), closeTo(0, 0.001));
    expect(alignFor(0.0, 1672, 941, 390, 844), -1);
    expect(alignFor(1.0, 1672, 941, 390, 844), 1);
    // A tall picture that already fits needs no shifting.
    expect(alignFor(0.5, 941, 1672, 390, 844), closeTo(0, 0.001));
  });

  test('kira on special days', () {
    expect(wearsKira('auto', DateTime(2026, 12, 17)), isTrue);
    expect(wearsKira('auto', DateTime(2026, 12, 18)), isFalse);
    expect(wearsKira('kira', DateTime(2026, 12, 18)), isTrue);
    expect(wearsKira('usual', DateTime(2026, 12, 17)), isFalse);
    expect(occasionOn(DateTime(2027, 2, 21)), contains('King'));
  });

  test('she walks in the park, sits when quiet at home, stands to talk', () {
    String pose({String place = 'room', bool kira = false, bool talking = false, bool walking = false, int quiet = 0, bool speaking = false}) =>
        choosePose(place: place, kira: kira, talking: talking, walking: walking, quietSeconds: quiet, speaking: speaking);
    expect(pose(walking: true), 'walk');
    expect(pose(quiet: 100), 'sit');
    expect(pose(talking: true, quiet: 100), 'stand');
    expect(pose(talking: true, speaking: true), 'talk');
    expect(pose(kira: true, speaking: true), 'kira');
    expect(choosePose(place: 'garden', kira: true, talking: false, walking: true, quietSeconds: 0, sleeping: true), 'sleep');
    expect(choosePose(place: 'room', kira: false, talking: true, walking: false, quietSeconds: 0, speaking: true, pajamas: true), 'pajamas');
    expect(choosePose(place: 'room', kira: false, talking: false, walking: false, quietSeconds: 0, sleeping: true, oneShot: 'toBed'), 'toBed');
    expect(pose(place: 'garden'), 'walk');
    expect(pose(place: 'garden', talking: true), 'standOut');
    expect(pose(place: 'cafe'), 'standOut');
    expect(pose(kira: true, place: 'garden'), 'kira');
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
}
