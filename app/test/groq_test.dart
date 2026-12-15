// Groq as the everyday brain, Gemini for searches, free news feeds,
// and the Groq voice joining pieces together.
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yura/core/brain.dart';
import 'package:yura/core/news.dart';
import 'package:yura/core/real_voice.dart';
import 'package:yura/core/settings.dart';
import 'package:yura/core/persona.dart';
import 'package:yura/core/util.dart';

http.Response _json(Object o, [int code = 200]) => http.Response(jsonEncode(o), code, headers: {'content-type': 'application/json'});

http.Response _gemini(String text) => _json({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': text}
            ]
          }
        }
      ]
    });

http.Response _groqReply(String text) => _json({
      'choices': [
        {
          'message': {'role': 'assistant', 'content': text}
        }
      ]
    });

final _groqModels = {
  'data': [
    {'id': 'openai/gpt-oss-120b'},
    {'id': 'llama-3.3-70b-versatile'},
    {'id': 'groq/compound'},
    {'id': 'whisper-large-v3'},
  ]
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetBrainMemory();
  });

  Future<String> ask(Settings s, String said, http.Client c, {String context = 'y'}) =>
      http.runWithClient(() => think(settings: s, system: (stable: 'x', context: context), history: [(role: 'hiro', text: said)]), () => c);

  test('everyday chat goes to Groq, searches go to Gemini', () async {
    final hosts = <String>[];
    final client = MockClient((req) async {
      hosts.add('${req.url.host}${req.url.path}');
      if (req.url.host == 'api.groq.com') {
        if (req.method == 'GET') return _json(_groqModels);
        expect(req.headers['authorization'], 'Bearer gsk_TEST');
        final body = jsonDecode(req.body);
        expect(body['messages'][0]['role'], 'system');
        expect(body['messages'].last['content'], isNotEmpty);
        return _groqReply('[[mode=normal; mood=happy; place=room]]\nHi from Groq!');
      }
      if (req.method == 'GET') return _json({'models': []});
      return _gemini('[[mode=normal; mood=happy; place=room]]\nFrom Google!');
    });
    final s = Settings()
      ..key = 'AIzaTEST'
      ..groqKey = 'gsk_TEST';
    expect(await ask(s, 'how was your day?', client), contains('Groq'));
    expect(await ask(s, "what's the price of bitcoin right now?", client), contains('Google'));
    // News with headlines from the feeds: no search needed, Groq writes it.
    expect(await ask(s, "what's the latest news?", client, context: "TODAY'S HEADLINES (from news feeds, just now):\nWorld:\n- Something"), contains('Groq'));
  });

  test('when one runs out, the other answers', () async {
    var groqCalls = 0;
    final client = MockClient((req) async {
      if (req.url.host == 'api.groq.com') {
        if (req.method == 'GET') return _json(_groqModels);
        groqCalls++;
        return _json({'error': {'message': 'Rate limit reached for requests per day (RPD). Please try again in 7m12.5s.', 'type': 'requests', 'code': 'rate_limit_exceeded'}}, 429);
      }
      if (req.method == 'GET') return _json({'models': []});
      return _gemini('[[mode=normal; mood=happy; place=room]]\nGemini covers.');
    });
    final s = Settings()
      ..key = 'AIzaTEST'
      ..groqKey = 'gsk_TEST';
    expect(await ask(s, 'tell me a joke', client), contains('Gemini covers'));
    expect(groqCalls, 2); // both Groq chat models were tried, then rested
    // Rested models are skipped next time (straight to Gemini).
    expect(await ask(s, 'another one', client), contains('Gemini covers'));
    expect(groqCalls, 2);
  });

  test('Groq alone works (no Gemini key), and a bad key is named', () async {
    final ok = MockClient((req) async => req.method == 'GET' ? _json(_groqModels) : _groqReply('<think>hmm</think>Hello!'));
    final s = Settings()..groqKey = 'gsk_TEST';
    expect(s.hasBrain, isTrue);
    expect(await ask(s, 'hi', ok), 'Hello!');
    resetBrainMemory();
    final bad = MockClient((req) async => _json({'error': {'message': 'Invalid API Key'}}, 401));
    await expectLater(ask(s, 'hi', bad), throwsA(isA<BrainError>().having((e) => e.kind, 'kind', 'badkey')));
  });

  test('search and news are told apart', () {
    for (final t in ['who won the match yesterday', 'price of gold', 'search for cheap flights', 'latest iPhone', 'is it true that']) {
      expect(wantsSearch(t), isTrue, reason: t);
    }
    for (final t in ['how are you', 'tell me a joke', 'I am tired', 'play some music']) {
      expect(wantsSearch(t), isFalse, reason: t);
    }
    for (final t in ["what's the news", 'Bhutan news', 'news on the world', 'Good morning! Give me my morning brief: today\'s weather here, then the top Bhutan news']) {
      expect(wantsNews(t), isTrue, reason: t);
    }
    expect(wantsNews('news about the new airport'), isFalse); // specific: search instead
  });

  test('headlines are read from RSS', () async {
    const xml = '''<?xml version="1.0"?><rss><channel><title>Kuensel</title>
<item><title><![CDATA[Gelephu Mindfulness City &#8211; new phase]]></title></item>
<item><title>Rain expected in Thimphu &amp; Paro</title></item></channel></rss>''';
    expect(rssTitles(xml), ['Gelephu Mindfulness City – new phase', 'Rain expected in Thimphu & Paro']);
    final h = await headlines(client: MockClient((req) async => http.Response(xml, 200)));
    expect(h['Bhutan'], isNotEmpty);
    expect(headlinesText(h), contains("TODAY'S HEADLINES"));
  });

  test('Groq voice: long text goes in pieces of 200 letters, joined into one sound', () async {
    final long = List.filled(30, 'This is a fairly long sentence,').join(' ');
    final parts = GroqVoice.pieces(long);
    expect(parts.length, greaterThan(1));
    expect(parts.every((p) => p.length <= 201), isTrue);
    expect(parts.join(' ').replaceAll(RegExp(r'\s+'), ' '), long);

    final piece = pcmToWav(Uint8List.fromList(List.filled(100, 7)), rate: 24000);
    expect(readWav(piece)!.pcm.length, 100);
    var calls = 0;
    final client = MockClient((req) async {
      calls++;
      final body = jsonDecode(req.body);
      expect(body['model'], 'canopylabs/orpheus-v1-english');
      expect((body['input'] as String).length, lessThanOrEqualTo(215));
      return http.Response.bytes(piece, 200, headers: {'content-type': 'audio/wav'});
    });
    final s = Settings()..groqKey = 'gsk_TEST';
    final wav = await http.runWithClient(() => GroqVoice().make(s, long, 'happy'), () => client);
    expect(calls, parts.length);
    expect(readWav(wav!)!.pcm.length, 100 * parts.length);
  });

  test('her sounds become real sounds only when Hiro picked them', () {
    const picked = {'laugh': '[laugh]', 'humph': '[scoff]', 'yawn': '<yawn>'};
    expect(withSounds('Haha, you wish! Humph. Hwaaah… so sleepy.', picked), '[laugh] , you wish! [scoff] <yawn> so sleepy.');
    expect(withSounds('Hehe, ugh.', picked), 'Hehe, ugh.'); // not picked: she says the word
    expect(withSounds('Haha', {}), 'Haha');
    expect(withSounds('That hat is ahead of me.', groqSoundList.map((k, v) => MapEntry(k, v.tags.first))), 'That hat is ahead of me.');
    final st = Settings()..groqSounds = {'sigh': '[sigh]'};
    expect((Settings()..fromJson(st.toJson())).groqSounds, {'sigh': '[sigh]'});
  });

  test('camera mode: she sees the picture (Groq eyes first, Gemini if they rest)', () async {
    final seen = <String>[];
    var groqDown = false;
    final client = MockClient((req) async {
      if (req.url.host == 'api.groq.com') {
        if (req.method == 'GET') return _json(_groqModels);
        final body = jsonDecode(req.body);
        seen.add('groq ${body['model']}');
        final last = body['messages'].last;
        expect(last['content'][1]['image_url']['url'], startsWith('data:image/jpeg;base64,'));
        expect(last['content'][0]['text'], 'what is this?');
        if (groqDown) return http.Response(jsonEncode({'error': {'message': 'rate limit'}}), 429);
        return _groqReply('[[mode=normal; mood=happy; place=room]]\nThat is a momo stall!');
      }
      if (req.method == 'GET') return _json({'models': []});
      final body = jsonDecode(req.body);
      final parts = body['contents'].last['parts'] as List;
      expect(parts.any((p) => p['inlineData']?['mimeType'] == 'image/jpeg'), isTrue);
      seen.add('gemini');
      return _gemini('[[mode=normal; mood=happy; place=room]]\nI see momos!');
    });
    final s = Settings()
      ..key = 'AIzaTEST'
      ..groqKey = 'gsk_TEST';
    Future<String> look() => http.runWithClient(
        () => think(settings: s, system: (stable: 'x', context: 'y'), history: [(role: 'hiro', text: 'what is this?')], image: Uint8List.fromList([1, 2, 3])), () => client);
    expect(await look(), contains('momo stall'));
    expect(seen.first, startsWith('groq meta-llama/llama-4'));
    groqDown = true;
    resetBrainMemory();
    seen.clear();
    expect(await look(), contains('I see momos'));
    expect(seen.last, 'gemini');
  });

  test('fast answers: she streams, and starts on the quick model', () async {
    final asked = <String>[];
    final client = MockClient((req) async {
      if (req.method == 'GET') return _json(_groqModels);
      final body = jsonDecode(req.body);
      asked.add(body['model']);
      expect(body['stream'], true);
      final words = ['[[mode=normal; mood=tease', ']]\nHumph, you took', ' your time. I was ', 'waiting! Anyway, hi.'];
      final sse = [for (final w in words) 'data: ${jsonEncode({'choices': [{'delta': {'content': w}}]})}\n\n', 'data: [DONE]\n\n'].join();
      return http.Response(sse, 200, headers: {'content-type': 'text/event-stream'});
    });
    final s = Settings()..groqKey = 'gsk_TEST';
    final soFar = <String>[];
    final chunks = SpeechChunker();
    final said = <String>[];
    final reply = await http.runWithClient(
        () => think(settings: s, system: (stable: 'x', context: 'y'), history: [(role: 'hiro', text: 'hello')], onText: (t) {
              soFar.add(t);
              said.addAll(chunks.feed(t));
            }),
        () => client);
    expect(asked.first, 'llama-3.3-70b-versatile');
    expect(reply, contains('Anyway, hi.'));
    expect(soFar.length, 4);
    expect(chunks.mood, 'tease');
    // The first sentence was ready before the reply was done.
    expect(said, ['Humph, you took your time.', 'I was waiting!']);
    said.addAll(chunks.finish(parseReply(reply).text));
    expect(said.last, 'Anyway, hi.');
    // Hard questions go to the thinking model first.
    expect(wantsDeepThink('explain how does a rocket engine work'), isTrue);
    expect(wantsDeepThink('what is 25 * 4'), isTrue);
    expect(wantsDeepThink('hey yura what are you doing'), isFalse);
  });

  test('speech chunks: hidden lines never spoken, a long answer stops politely', () {
    final c = SpeechChunker();
    expect(c.feed('[[mode=normal; mood=happy]]\nOkay! '), isEmpty); // too short alone
    expect(c.feed('[[mode=normal; mood=happy]]\nOkay! I set your alarm. [[alarm se'), ['Okay! I set your alarm.']);
    expect(c.feed('[[mode=normal; mood=happy]]\nOkay! I set your alarm. [[alarm set=7:00]] Sleep well'), isEmpty);
    expect(c.finish('Okay! I set your alarm.  Sleep well, Hiro.'), ['Sleep well, Hiro.']);
    final long = SpeechChunker();
    final text = List.generate(30, (i) => 'This is sentence number $i of a long answer.').join(' ');
    final got = long.feed('$text More');
    expect(got.single.length, greaterThan(300));
    expect(long.feed('$text More words.  And more.'), isEmpty);
    expect(long.finish('$text More words. And more.'), ['The rest is in the chat, Hiro.']);
  });

  test('noise is not taken for speech', () {
    Map seg(double noSpeech, double sure) => {'no_speech_prob': noSpeech, 'avg_logprob': sure};
    expect(realSpeech({'text': ' Hey Yura, open WhatsApp.', 'segments': [seg(0.05, -0.3)]}), 'Hey Yura, open WhatsApp.');
    expect(realSpeech({'text': 'Hey Yura.', 'segments': [seg(0.85, -0.4)]}, strict: true), ''); // the ears were sure nobody spoke
    expect(realSpeech({'text': 'Hey Yura.', 'segments': [seg(0.7, -1.1)]}, strict: true), ''); // probably silence and an unsure guess
    expect(realSpeech({'text': 'Hey Yura.', 'segments': [seg(0.3, -0.85)]}, strict: true), 'Hey Yura.'); // an accent makes her less sure, but it was speech
    expect(realSpeech({'text': 'Yura.', 'segments': [seg(0.2, -1.8)]}, strict: true), ''); // a wild guess
    expect(realSpeech({'text': 'Yura.', 'segments': [seg(0.2, -1.4)]}, strict: true), 'Yura.'); // his accent: unsure, but he said it
    expect(realSpeech({'text': 'Open YouTube and play anime', 'segments': [seg(0.3, -1.6)]}), 'Open YouTube and play anime'); // never drop real words
    expect(realSpeech({'text': 'Thank you.', 'segments': [seg(0.1, -0.2)]}), ''); // what noise usually "says"
    expect(realSpeech({'text': 'Thanks for watching!'}), '');
    expect(realSpeech({'text': 'Yura, Hiro.'}, strict: true), ''); // the spelling hint echoed back
    expect(realSpeech({'text': 'Thank you Yura, that helps'}), 'Thank you Yura, that helps');
  });
  test('the spelling hints are not taken for speech (no "Kuzuzangpo la" from nowhere)', () {
    expect(realSpeech({'text': 'Kuzuzangpo la.'}), '');
    expect(realSpeech({'text': 'Thimphu, Paro.'}), '');
    expect(realSpeech({'text': 'Kuzuzangpo la, Yura!'}), 'Kuzuzangpo la, Yura!'); // really greeting her
    expect(realSpeech({'text': 'Kuzuzangpo la, how are you?'}), isNotEmpty);
  });
  test('any language: unsure in English, she listens again in whatever language it was', () async {
    final s = Settings()..groqKey = 'k';
    var calls = 0;
    final c = MockClient((req) async {
      calls++;
      final english = req.body.contains('name="language"');
      final body = english
          ? {'text': 'Mera naam hai', 'language': 'english', 'segments': [{'avg_logprob': -0.9, 'no_speech_prob': 0.1}]}
          : {'text': 'मेरा नाम हीरो है', 'language': 'hindi', 'segments': [{'avg_logprob': -0.3, 'no_speech_prob': 0.1}]};
      return http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json'});
    });
    final heard = await http.runWithClient(() => groqHear(s, Uint8List(100)), () => c);
    expect(heard, 'मेरा नाम हीरो है');
    expect(calls, 2);
    // Sure in English: one listen only.
    calls = 0;
    final sure = MockClient((req) async {
      calls++;
      return _json({'text': 'Play some music', 'language': 'english', 'segments': [{'avg_logprob': -0.2, 'no_speech_prob': 0.1}]});
    });
    expect(await http.runWithClient(() => groqHear(s, Uint8List(100)), () => sure), 'Play some music');
    expect(calls, 1);
  });
}
