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
    expect(asked.last, contains('gemini-3-flash-preview'));
  });

  test('brain errors are named', () async {
    final s = Settings()..key = 'AIzaTEST';
    Future<String> run(int code, String msg) => http.runWithClient(
        () => think(settings: s, system: (stable: 'x', context: 'y'), history: [(role: 'hiro', text: 'hi')]),
        () => MockClient((_) async => _json({'error': {'message': msg}}, code)));
    await expectLater(run(429, 'quota'), throwsA(isA<BrainError>().having((e) => e.kind, 'kind', 'quota')));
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
}
