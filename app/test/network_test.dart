// Pretend-Google tests: the brain and the Real voice talk to a fake server
// that answers the way Gemini does, including a retired model.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yura/core/brain.dart';
import 'package:yura/core/real_voice.dart';
import 'package:yura/core/settings.dart';

http.Response _json(Object o, [int code = 200]) => http.Response(jsonEncode(o), code, headers: {'content-type': 'application/json'});

final _models = {
  'models': [
    {'name': 'models/gemini-2.5-pro', 'supportedGenerationMethods': ['generateContent']},
    {'name': 'models/gemini-3-flash-preview', 'supportedGenerationMethods': ['generateContent', 'countTokens']},
    {'name': 'models/gemini-2.5-flash-preview-tts', 'supportedGenerationMethods': ['generateContent']},
    {'name': 'models/text-embedding-004', 'supportedGenerationMethods': ['embedContent']},
  ]
};

void main() {
  setUp(resetBrainMemory);
  test('brain switches from a retired model to a working one', () async {
    final asked = <String>[];
    final client = MockClient((req) async {
      asked.add(req.url.path);
      expect(req.headers['x-goog-api-key'], 'AIzaTEST');
      if (req.method == 'GET') return _json(_models);
      final body = jsonDecode(req.body);
      expect(body['contents'][0]['role'], 'user');
      if (req.url.path.contains('gemini-2.5-pro')) {
        return _json({'error': {'code': 404, 'message': 'This model models/gemini-2.5-pro is no longer available to new users.'}}, 404);
      }
      return _json({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': '[[mode=normal; mood=happy; place=room]]\nHi Hiro!'}
              ]
            }
          }
        ]
      });
    });
    final s = Settings()
      ..key = 'AIzaTEST'
      ..model = 'gemini-2.5-pro';
    final reply = await http.runWithClient(
        () => think(settings: s, system: (stable: 'x', context: 'y'), history: [(role: 'yura', text: 'Hello!'), (role: 'hiro', text: 'hi')]), () => client);
    expect(reply, contains('Hi Hiro!'));
    expect(s.model, 'gemini-3-flash-preview');
    await Future.delayed(const Duration(milliseconds: 50)); // counting is saved in the background
    expect(refusedToday, greaterThanOrEqualTo(1)); // the gone model was a refused try
    expect(usageToday['gemini-3-flash-preview'], 1); // only real answers count as messages
    expect(usageToday.containsKey('gemini-2.5-pro'), isFalse);
    expect(asked.last, contains('gemini-3-flash-preview'));
  });

  test('brain errors are named', () async {
    final s = Settings()..key = 'AIzaTEST';
    Future<String> run(int code, String msg) => http.runWithClient(
        () => think(settings: s, system: (stable: 'x', context: 'y'), history: [(role: 'hiro', text: 'hi')]),
        () => MockClient((_) async => _json({'error': {'message': msg}}, code)));
    await expectLater(run(429, 'quota'), throwsA(isA<BrainError>().having((e) => e.kind, 'kind', 'quota')));
    expect(geminiOut, isTrue); // the phone writes down his voice until Google refills
    resetBrainMemory();
    expect(geminiOut, isFalse);
    await expectLater(run(400, 'User location is not supported for the API use.'), throwsA(isA<BrainError>().having((e) => e.kind, 'kind', 'region')));
    await expectLater(run(400, 'API key not valid'), throwsA(isA<BrainError>().having((e) => e.kind, 'kind', 'badkey')));
  });

  test('real voice returns a playable wav, and rests after the limit', () async {
    final s = Settings()..key = 'AIzaTEST';
    var limit = false;
    final client = MockClient((req) async {
      if (req.method == 'GET') return _json(_models);
      if (limit) return _json({'error': {'message': 'Resource exhausted'}}, 429);
      final body = jsonDecode(req.body);
      expect(body['generationConfig']['responseModalities'], ['AUDIO']);
      return _json({
        'candidates': [
          {
            'content': {
              'parts': [
                {'inlineData': {'mimeType': 'audio/L16;codec=pcm;rate=24000', 'data': base64Encode(List.filled(960, 0))}}
              ]
            }
          }
        ]
      });
    });
    final rv = RealVoice();
    final wav = await http.runWithClient(() => rv.make(s, 'Hi Hiro', 'happy'), () => client);
    expect(wav, isNotNull);
    expect(String.fromCharCodes(wav!.sublist(0, 4)), 'RIFF');
    expect(wav.length, 960 + 44);
    expect(s.ttsModel, 'gemini-2.5-flash-preview-tts');
    limit = true;
    final none = await http.runWithClient(() => rv.make(s, 'again', 'neutral'), () => client);
    expect(none, isNull);
    expect(rv.resting, isTrue);
  });

  test('when the model is busy she borrows another one for that message', () async {
    final asked = <String>[];
    final client = MockClient((req) async {
      if (req.method == 'GET') return _json(_models);
      asked.add(req.url.path);
      if (req.url.path.contains('gemini-3-flash-preview')) {
        return _json({'error': {'message': 'This model is currently experiencing high demand.'}}, 503);
      }
      return _json({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'Hi from the backup!'}
              ]
            }
          }
        ]
      });
    });
    final s = Settings()
      ..key = 'AIzaTEST'
      ..model = 'gemini-3-flash-preview';
    final reply = await http.runWithClient(() => think(settings: s, system: (stable: 'x', context: 'y'), history: [(role: 'hiro', text: 'hi')]), () => client);
    expect(reply, 'Hi from the backup!');
    expect(s.model, 'gemini-3-flash-preview'); // busy is temporary: keep her usual model
    expect(asked.last, contains('gemini-2.5-pro'));
    // The next message goes straight to the backup, without waiting for the busy model.
    asked.clear();
    await http.runWithClient(() => think(settings: s, system: (stable: 'x', context: 'y'), history: [(role: 'hiro', text: 'again')]), () => client);
    expect(asked, hasLength(1));
    expect(asked.single, contains('gemini-2.5-pro'));
  });

  test('voice falls back to plain words if the mood instruction is refused', () async {
    final s = Settings()..key = 'AIzaTEST';
    final bodies = <Map>[];
    final client = MockClient((req) async {
      if (req.method == 'GET') return _json(_models);
      final body = jsonDecode(req.body) as Map;
      bodies.add(body);
      if (body.containsKey('systemInstruction')) return _json({'error': {'message': 'Developer instruction is not enabled'}}, 400);
      return _json({
        'candidates': [
          {
            'content': {
              'parts': [
                {'inlineData': {'mimeType': 'audio/L16;codec=pcm;rate=24000', 'data': base64Encode(List.filled(480, 0))}}
              ]
            }
          }
        ]
      });
    });
    final wav = await http.runWithClient(() => RealVoice().make(s, 'Hi Hiro', 'tease'), () => client);
    expect(wav, isNotNull);
    expect(bodies.last['contents'][0]['parts'][0]['text'], 'Hi Hiro');
  });

  test('short "slow down" is waited out; a used-up model rests and is skipped next time', () async {
    final asked = <String>[];
    var slowOnce = true;
    final client = MockClient((req) async {
      if (req.method == 'GET') return _json(_models);
      asked.add(req.url.path);
      if (req.url.path.contains('gemini-3-flash-preview')) {
        if (slowOnce) {
          slowOnce = false;
          return _json({'error': {'message': 'Rate limit', 'details': [{'@type': 'type.googleapis.com/google.rpc.RetryInfo', 'retryDelay': '0.2s'}]}}, 429);
        }
        return _json({'error': {'message': 'Daily quota exceeded'}}, 429);
      }
      return _json({
        'candidates': [
          {'content': {'parts': [{'text': 'ok'}]}}
        ]
      });
    });
    final s = Settings()
      ..key = 'AIzaTEST'
      ..model = 'gemini-3-flash-preview';
    Future<String> ask() => http.runWithClient(() => think(settings: s, system: (stable: 'x', context: 'y'), history: [(role: 'hiro', text: 'hi')]), () => client);
    expect(await ask(), 'ok');
    expect(asked.where((a) => a.contains('gemini-3-flash-preview')), hasLength(2)); // waited, retried, then daily limit
    asked.clear();
    expect(await ask(), 'ok');
    expect(asked.where((a) => a.contains('gemini-3-flash-preview')), isEmpty); // resting until tomorrow
  });

  test('when every model fails she says so (and the helper still knows commands)', () async {
    final client = MockClient((req) async {
      if (req.method == 'GET') return _json(_models);
      return _json({'error': {'message': 'overloaded'}}, 503);
    });
    final s = Settings()..key = 'AIzaTEST';
    await expectLater(
        http.runWithClient(() => think(settings: s, system: (stable: 'x', context: 'y'), history: [(role: 'hiro', text: 'hi')]), () => client),
        throwsA(isA<BrainError>().having((e) => e.kind, 'kind', 'busy')));
    expect(helperReply('open insta', '', offline: false), contains('[[open app=insta]]'));
    expect(helperReply('remind me in 5 minutes to stretch', '', offline: false), isNot(contains('offline')));
    expect(helperReply('hi', '', offline: false), isNull);
    expect(offlineReply('hi', ''), contains('offline'));
  });

  test('a model that refuses Google Search or quick thinking is asked again the plain way', () async {
    final bodies = <Map>[];
    final client = MockClient((req) async {
      if (req.method == 'GET') return _json(_models);
      final body = jsonDecode(req.body) as Map;
      bodies.add(body);
      if (body['tools'] != null || body['generationConfig']['thinkingConfig'] != null) {
        return _json({'error': {'code': 404, 'message': 'models/x is not found or not supported'}}, 404);
      }
      return _json({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': '[[mode=normal]]\nStill here!'}
              ]
            }
          }
        ]
      });
    });
    final s = Settings()
      ..key = 'AIzaTEST'
      ..model = 'gemini-3-flash-preview';
    final reply = await http.runWithClient(() => think(settings: s, system: (stable: 'x', context: 'y'), history: [(role: 'hiro', text: 'hi')]), () => client);
    expect(reply, contains('Still here!'));
    expect(s.model, 'gemini-3-flash-preview');
    expect(bodies.last['tools'], isNull);
  });
}
