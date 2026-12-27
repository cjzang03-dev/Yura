// Yura's brain: Groq (free, fast: everyday chat), Gemini (free, with Google
// Search: news, prices, scores) and Claude (paid, for later).
// think() picks the right one for each message and switches to the next one
// if it runs out.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'real_voice.dart' show pcmToWav;
import 'occasions.dart' show parseFestivalDates;
import 'settings.dart';

part 'groq.dart';

class BrainError implements Exception {
  final String kind; // nokey, badkey, region, quota, credits, busy, model, offline, blocked, empty, other
  final String message;
  final Duration? retryAfter; // Google sometimes says "try again in N seconds"
  BrainError(this.kind, [this.message = '', this.retryAfter]);
  @override
  String toString() => 'BrainError($kind): $message';
}

const claudeModels = {
  'claude-opus-5-5': 'Claude Opus 5.5 (smartest)',
  'claude-sonnet-5-5': 'Claude Sonnet 5.5 (cheaper)',
  'claude-haiku-5-5': 'Claude Haiku 5.5 (cheapest, fastest)',
};

typedef Turn = ({String role, String text}); // role: hiro | yura

/// One connection kept open to the brain (no new handshake every message: faster).
http.Client? _shared;
Zone? _sharedZone;
http.Client get _client {
  // A new client only when the zone changes (tests swap in a pretend server per zone).
  if (_shared == null || _sharedZone != Zone.current) {
    _shared = http.Client();
    _sharedZone = Zone.current;
  }
  return _shared!;
}

/// Web pages Google Search used for the last answer (title, link). Empty when she didn't search.
List<({String title, String url})> lastSources = [];

Future<String> think({
  required Settings settings,
  required ({String stable, String context}) system,
  required List<Turn> history,
  Uint8List? audio, // Hiro's voice message (Gemini listens to it directly)
  Uint8List? image, // camera mode: what she sees right now (jpeg)
  void Function(String soFar)? onText, // everyday Groq chat streams, so she can start talking early
}) async {
  if (!settings.hasBrain) {
    await Future.delayed(const Duration(milliseconds: 600));
    return demoReply(history.isEmpty ? '' : history.last.text, system.context);
  }
  lastSources = [];
  final said = history.isEmpty ? '' : history.last.text;
  // Fresh facts need a web search (Gemini's Google Search; Groq's web search
  // if Gemini is out). Everyday chat goes to Groq first, to save Gemini.
  final lookUp = audio == null && wantsSearch(said) && !system.context.contains("TODAY'S HEADLINES");
  // Plain news with the feeds down: one Google search at most, never Groq's
  // web search (it eats a whole day of Groq's free words in a few answers).
  final plainNews = wantsNews(said);
  final order = audio != null
      ? ['gemini']
      : image != null
      ? ['groqeyes', 'gemini']
      : settings.brain == 'claude'
      ? ['claude', 'gemini', 'groq']
      : lookUp
      ? ['gemini', if (!plainNews) 'groqsearch', 'groq', 'claude']
      : ['groq', 'gemini', 'claude'];
  final usable = order
      .where((b) => switch (b) {
            'claude' => settings.claudeKey.isNotEmpty,
            'groq' || 'groqsearch' || 'groqeyes' => settings.groqKey.isNotEmpty,
            _ => settings.key.isNotEmpty,
          })
      .toList();
  BrainError? first;
  for (final b in usable) {
    try {
      return switch (b) {
        'claude' => await _claude(settings.claudeKey, settings.claudeModel, settings.effort, system, history),
        'groqsearch' => await _groq(settings, system, history, search: true),
        'groqeyes' => await groqSee(settings, system, history, image!),
        'groq' when lookUp => await _groq(
            settings,
            (stable: system.stable, context: '${system.context}\n(Web search is not available right now. If the answer needs fresh facts, say you could not look it up just now.)'),
            history,
          ),
        'groq' => await _groq(settings, system, history, onText: onText),
        _ => await _geminiAuto(settings, system, history, audio: audio, image: image),
      };
    } on BrainError catch (e) {
      // Keep the most useful reason (a Gemini quota note beats "Groq has no key").
      if (first == null || (first.kind != 'quota' && e.kind == 'quota')) first = e;
      if (e.kind == 'offline') rethrow;
      if (!b.startsWith('groq') && !const ['quota', 'credits', 'busy', 'badkey', 'model'].contains(e.kind)) rethrow;
    }
  }
  throw first ?? BrainError('nokey');
}

/// Bhutan's festival dates move every year: she looks up a year's dates on the web.
Future<Map<String, String>> lookUpFestivals(Settings settings, int year) async {
  final ask = 'Search the web for the official Bhutan public holiday dates in $year for: Losar, Thimphu Tshechu, '
      'Blessed Rainy Day, Dashain. Reply ONLY with one line per day, like "$year-02-07 | Losar". No other text.';
  final reply = await think(
    settings: settings,
    system: (stable: 'You look up dates on the web and answer only in the requested format.', context: ''),
    history: [(role: 'hiro', text: ask)],
  );
  return parseFestivalDates(reply, year);
}

/* ---------------- Gemini (free) ---------------- */
/// Google retires models often. If the chosen one is gone, Yura asks Google
/// which models this key can use, picks the best free one, and remembers it.
/// (The caller saves settings when settings.model changed.)
// How she stays reliable on the free plan:
// - each model has its own limits, so when one is busy or used up she rests it
//   and uses the next best one (stable models first, previews last);
// - a short "slow down" (per-minute limit) is waited out instead;
// - a model Google retired is replaced for good;
// - the model that worked is used first for the next hour.
String? _backup;
DateTime _backupUntil = DateTime(2000);
List<String>? _modelCache;
DateTime _modelCacheAt = DateTime(2000);
final Map<String, DateTime> _resting = {};
final Set<String> _retired = {};

/// When Gemini's free messages are all used up, until when. While they are,
/// Hiro's voice is written down by the phone instead (so "play music",
/// "open YouTube" and the other no-brain commands still work).
DateTime geminiOutUntil = DateTime(2000);
bool get geminiOut => DateTime.now().isBefore(geminiOutUntil);

Future<List<String>> _models(String key) async {
  if (_modelCache == null || _modelCache!.isEmpty || DateTime.now().difference(_modelCacheAt).inHours >= 6) {
    final list = await listGeminiModels(key);
    if (list.isNotEmpty) {
      _modelCache = list;
      _modelCacheAt = DateTime.now();
    }
  }
  return _modelCache ?? const [];
}

/// Free daily limits reset at midnight Pacific time (about 08:00 UTC).
DateTime _nextQuotaReset(DateTime now) => nextQuotaReset(now);

/// When Google's free day starts again (midnight Pacific, about 2 pm in Bhutan).
DateTime nextQuotaReset(DateTime now) {
  final u = now.toUtc();
  var reset = DateTime.utc(u.year, u.month, u.day, 8);
  if (!reset.isAfter(u)) reset = reset.add(const Duration(days: 1));
  return reset.toLocal();
}

Future<String> _geminiAuto(Settings settings, ({String stable, String context}) system, List<Turn> history, {Uint8List? audio, Uint8List? image, bool search = true}) async {
  const recoverable = ['model', 'busy', 'quota', 'empty'];
  final now = DateTime.now();
  final first = <String>[
    if (_backup != null && now.isBefore(_backupUntil)) _backup!,
    if (!_retired.contains(settings.model)) settings.model,
  ];
  List<String>? rest; // the other models, fetched only if needed
  BrainError? last;
  final tried = <String>{};
  final started = DateTime.now();
  var missing = 0;
  final missingNames = <String>[];
  final quotaNotes = <String>[];

  Future<String?> attempt(String m) async {
    tried.add(m);
    for (var round = 0; round < 2; round++) {
      try {
        final reply = await _gemini(settings.key, m, system, history, audio: audio, image: image, search: search && image == null);
        _resting.remove(m);
        geminiOutUntil = DateTime(2000);
        if (m != settings.model) {
          if (_retired.contains(settings.model)) {
            settings.model = m; // her old model is gone: this one becomes her usual
          } else {
            _backup = m;
            _backupUntil = DateTime.now().add(const Duration(hours: 1));
          }
        } else if (_backup != null && m == settings.model) {
          _backup = null; // her usual model is fine again
        }
        return reply;
      } on BrainError catch (e) {
        if (!recoverable.contains(e.kind)) rethrow;
        last = e;
        final perDay = e.message.contains('per day'); // the day's limit, whatever the retry says
        if (e.kind == 'quota' && !perDay && e.retryAfter != null && e.retryAfter! <= const Duration(seconds: 20) && round == 0) {
          await Future.delayed(e.retryAfter! + const Duration(milliseconds: 300)); // just "slow down"
          continue;
        }
        switch (e.kind) {
          case 'model':
            _retired.add(m);
            missing++;
            missingNames.add(m);
            _modelCache = null; // the list may be old: fetch a fresh one
          case 'quota':
            quotaNotes.add(e.message);
            _resting[m] = !perDay && e.retryAfter != null && e.retryAfter! < const Duration(minutes: 10) ? DateTime.now().add(e.retryAfter!) : _nextQuotaReset(DateTime.now());
          default: // busy, empty, slow
            _resting[m] = DateTime.now().add(const Duration(minutes: 10));
        }
        if (m == _backup) _backup = null;
        return null;
      }
    }
    return null;
  }

  bool fresh(String m) => !_retired.contains(m) && !tried.contains(m) && !(_resting[m]?.isAfter(DateTime.now()) ?? false);

  for (final m in first) {
    if (!fresh(m)) continue;
    final r = await attempt(m);
    if (r != null) return r;
  }
  rest = rankGeminiModels((await _models(settings.key)).where((m) => !first.contains(m)).toList());
  for (final m in rest) {
    // A missing model (404) answers instantly, so those don't use up the tries.
    if (tried.length - missing >= 5 || tried.length >= 15 || DateTime.now().difference(started).inSeconds > 75) break;
    if (!fresh(m)) continue;
    final r = await attempt(m);
    if (r != null) return r;
  }
  // Everything is resting: try the one that rests the shortest, once.
  if (tried.isEmpty) {
    final all = [...first, ...rest].where((m) => !_retired.contains(m)).toList()
      ..sort((a, b) => (_resting[a] ?? DateTime(2000)).compareTo(_resting[b] ?? DateTime(2000)));
    if (all.isNotEmpty) {
      final r = await attempt(all.first);
      if (r != null) return r;
    }
  }
  final err = last ?? BrainError('busy', 'all models are resting');
  if (err.kind == 'quota') {
    final wait = err.retryAfter;
    geminiOutUntil = !err.message.contains('per day') && wait != null && wait < const Duration(minutes: 10) ? DateTime.now().add(wait) : _nextQuotaReset(DateTime.now());
    throw BrainError('quota', '${quotaNotes.join(' | ')} · sent today: ${usageToday.entries.map((e) => '${e.key} ${e.value}').join(', ')}', err.retryAfter);
  }
  if (err.kind == 'model') {
    // Say exactly what Google answered and which models were tried, for fixing.
    throw BrainError('model', '${err.message} · tried: ${missingNames.join(', ')} · list: ${rest.take(8).join(', ')}');
  }
  throw err;
}

/// Forget the remembered backup (used by tests and when the key changes).
void resetBrainMemory() {
  _shared = null;
  _backup = null;
  _modelCache = null;
  _resting.clear();
  geminiOutUntil = DateTime(2000);
  _retired.clear();
  _groqList = null;
  _groqResting.clear();
}

/// Models this key may chat with (ids like "gemini-3-flash").
Future<List<String>> listGeminiModels(String key, {bool speech = false}) async {
  final out = <String>[];
  String? page;
  try {
    for (var i = 0; i < 5; i++) {
      final res = await http
          .get(Uri.parse('$_geminiBase/models?pageSize=100${page != null ? '&pageToken=$page' : ''}'), headers: {'x-goog-api-key': key})
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) break;
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      for (final m in (j['models'] as List? ?? const [])) {
        final name = '${m['name']}'.replaceFirst('models/', '');
        final methods = (m['supportedGenerationMethods'] as List? ?? const []).map((x) => '$x');
        if (methods.contains('generateContent') && (speech ? isSpeechModel(name) : isChatModel(name))) out.add(name);
      }
      page = j['nextPageToken'] as String?;
      if (page == null || page.isEmpty) break;
    }
  } catch (_) {}
  return out;
}

bool isChatModel(String id) =>
    id.startsWith('gemini-') && !RegExp(r'tts|image|embed|live|audio|robotics|computer|native|aqa|learnlm|thinking-exp|customtools').hasMatch(id);

bool isSpeechModel(String id) => id.startsWith('gemini-') && id.contains('tts');

/// Best voice model: the newest flash TTS (pro voices have a much smaller free limit).
String? pickSpeechModel(List<String> ids) {
  double score(String id) {
    final v = double.tryParse(RegExp(r'gemini-(\d+(?:\.\d+)?)').firstMatch(id)?.group(1) ?? '') ?? 0;
    return v * 10 + (id.contains('flash') ? 50 : 0) - (id.contains('pro') ? 20 : 0) - (id.contains('lite') ? 5 : 0);
  }

  final list = ids.where(isSpeechModel).toList()..sort((a, b) => score(b).compareTo(score(a)));
  return list.firstOrNull;
}

/// Best everyday models first: the newest "flash" (fast, most generous free limit).
List<String> rankGeminiModels(List<String> ids) {
  double score(String id) {
    final v = double.tryParse(RegExp(r'gemini-(\d+(?:\.\d+)?)').firstMatch(id)?.group(1) ?? '') ?? 0;
    var s = v * 10;
    if (id.contains('flash')) s += 50;
    if (id.contains('lite')) s -= 30;
    if (id.contains('pro')) s -= 10; // smarter but a much smaller free limit
    if (id.contains('preview') || id.contains('exp')) s -= 15; // previews get overloaded much more often
    if (RegExp(r'-\d{3}$|-\d{2}-\d{4}$|-\d{2}-\d{2}$').hasMatch(id)) s -= 1; // dated copies
    if (id.endsWith('-latest')) s -= 2;
    return s;
  }

  return ids.where(isChatModel).toList()..sort((a, b) => score(b).compareTo(score(a)));
}

String? pickGeminiModel(List<String> ids) => rankGeminiModels(ids).firstOrNull;

/// Gemini wants the chat to start with Hiro and to take turns (Hiro, Yura,
/// Hiro…). Her greeting comes first and two of her messages can sit together,
/// so leading Yura lines are dropped and neighbours from the same side merged.
List<Map<String, dynamic>> geminiTurns(List<Turn> history) {
  final out = <Map<String, dynamic>>[];
  for (final t in history) {
    final role = t.role == 'hiro' ? 'user' : 'model';
    if (t.text.trim().isEmpty) continue;
    if (out.isEmpty && role == 'model') continue;
    if (out.isNotEmpty && out.last['role'] == role) {
      out.last['parts'][0]['text'] += '\n${t.text}';
    } else {
      out.add({
        'role': role,
        'parts': [
          {'text': t.text}
        ]
      });
    }
  }
  return out;
}

const _geminiBase = 'https://generativelanguage.googleapis.com/v1beta';

/// The request Gemini gets. Typed as dynamic maps so extra settings can be added.
Map<String, dynamic> geminiBody(String model, ({String stable, String context}) system, List<Turn> history, {Uint8List? audio, Uint8List? image, bool search = false}) {
  final body = <String, dynamic>{
    'systemInstruction': {
      'parts': [
        {'text': '${system.stable}\n\n${system.context}'}
      ]
    },
    'contents': geminiTurns(history),
    'generationConfig': <String, dynamic>{'temperature': 0.9, 'maxOutputTokens': 2048},
    // Roasts, swearing and blunt talk aren't blocked as "harassment"; real harm still is.
    'safetySettings': [
      {'category': 'HARM_CATEGORY_HARASSMENT', 'threshold': 'BLOCK_NONE'}, // swearing and roasts never blocked
      for (final c in ['HARM_CATEGORY_HATE_SPEECH', 'HARM_CATEGORY_DANGEROUS_CONTENT'])
        {'category': c, 'threshold': 'BLOCK_ONLY_HIGH'},
    ],
  };
  if (image != null && (body['contents'] as List).isNotEmpty) {
    final last = (body['contents'] as List).last as Map<String, dynamic>;
    last['parts'] = <Map<String, dynamic>>[
      ...(last['parts'] as List).cast<Map<String, dynamic>>(),
      {
        'inlineData': {'mimeType': 'image/jpeg', 'data': base64Encode(image)}
      },
    ];
  }
  // Flash models answer faster when they skip deep thinking.
  if (audio != null && (body['contents'] as List).isNotEmpty) {
    final last = (body['contents'] as List).last as Map<String, dynamic>;
    last['parts'] = [
      {'text': "(Hiro's voice message is attached. Listen to it.)"},
      {
        'inlineData': {'mimeType': 'audio/wav', 'data': base64Encode(audio)}
      },
    ];
  }
  // Flash models answer fastest with the least thinking.
  if (model.contains('gemini-2.5-flash')) {
    body['generationConfig']['thinkingConfig'] = <String, dynamic>{'thinkingBudget': 0};
  } else if (model.contains('flash') && !model.contains('gemini-2')) {
    body['generationConfig']['thinkingConfig'] = <String, dynamic>{'thinkingLevel': 'minimal'};
  }
  // Live Google Search: she looks things up herself when the answer needs fresh facts
  // (news, prices, scores, research). Simple chat doesn't search, so it stays fast.
  if (search && !model.contains('gemini-1')) {
    body['tools'] = [
      {'google_search': <String, dynamic>{}}
    ];
  }
  return body;
}

Future<String> _gemini(String key, String model, ({String stable, String context}) system, List<Turn> history, {Uint8List? audio, Uint8List? image, bool search = false}) async {
  final body = geminiBody(model, system, history, audio: audio, image: image, search: search);
  final url = '$_geminiBase/models/${Uri.encodeComponent(model)}:generateContent';

  var (status, data) = await _post(url, {'x-goog-api-key': key}, body);
  // Some models don't take a setting: drop it and ask again.
  for (var i = 0; i < 2 && status == 400; i++) {
    final msg = '${data['error']?['message']}'.toLowerCase();
    if (body['generationConfig']['thinkingConfig'] != null && msg.contains('thinking')) {
      final tc = (body['generationConfig'] as Map)['thinkingConfig'] as Map;
      if (tc['thinkingLevel'] == 'minimal') {
        tc['thinkingLevel'] = 'low';
      } else {
        (body['generationConfig'] as Map).remove('thinkingConfig');
      }
    } else if (body['tools'] != null && (msg.contains('search') || msg.contains('tool') || msg.contains('grounding'))) {
      body.remove('tools');
    } else {
      break;
    }
    (status, data) = await _post(url, {'x-goog-api-key': key}, body);
  }
  // Still refused (some models answer 404 or 400 to the newer extras like
  // Google Search or quick thinking): ask once more the plain, old way.
  if ((status == 404 || status == 400) && (body['tools'] != null || body['generationConfig']['thinkingConfig'] != null)) {
    body.remove('tools');
    (body['generationConfig'] as Map).remove('thinkingConfig');
    final (s2, d2) = await _post(url, {'x-goog-api-key': key}, body);
    if (s2 == 200 || s2 == 429 || s2 >= 500) (status, data) = (s2, d2);
  }
  unawaited(_countUse(model, answered: status == 200));
  if (status != 200) {
    final msg = '${data['error']?['message'] ?? 'HTTP $status'}';
    if (status == 429) throw BrainError('quota', '$model: ${_quotaInfo(data)}', _retryDelay(data));
    if (msg.toLowerCase().contains('location is not supported')) throw BrainError('region', msg);
    if (status == 404) throw BrainError('model', msg);
    if ((status == 400 && msg.toLowerCase().contains('api key')) || status == 403) throw BrainError('badkey', msg);
    if (status >= 500) throw BrainError('busy', msg);
    throw BrainError('other', msg);
  }
  final cand = (data['candidates'] as List?)?.firstOrNull;
  final parts = (cand?['content']?['parts'] as List?) ?? const [];
  final text = parts.where((p) => p['text'] != null && p['thought'] != true).map((p) => p['text']).join().trim();
  final chunks = (cand?['groundingMetadata']?['groundingChunks'] as List?) ?? const [];
  lastSources = [
    for (final c in chunks)
      if (c is Map && c['web'] is Map && c['web']['uri'] != null) (title: '${c['web']['title'] ?? 'source'}', url: '${c['web']['uri']}'),
  ];
  if (text.isEmpty) {
    if (cand?['finishReason'] == 'SAFETY' || data['promptFeedback']?['blockReason'] != null) throw BrainError('blocked');
    throw BrainError('empty');
  }
  return text;
}

/// Which Google limit was hit, e.g. "per day, free tier, limit 20" (from the error details).
String _quotaInfo(Map<String, dynamic> data) {
  final parts = <String>[];
  for (final d in (data['error']?['details'] as List? ?? const [])) {
    if (d is! Map) continue;
    for (final v in (d['violations'] as List? ?? const [])) {
      if (v is! Map) continue;
      final id = '${v['quotaId'] ?? v['quotaMetric'] ?? ''}';
      final when = id.contains('PerDay') ? 'per day' : id.contains('PerMinute') ? 'per minute' : id;
      final tier = id.contains('FreeTier') ? ', free tier' : '';
      final limit = v['quotaValue'] != null ? ', limit ${v['quotaValue']}' : '';
      parts.add('$when$tier$limit');
    }
  }
  final retry = _retryDelay(data);
  return parts.isEmpty
      ? '${data['error']?['message'] ?? 'quota'}'.split('.').first
      : '${parts.toSet().join(' + ')}${retry != null ? ', retry in ${retry.inSeconds}s' : ''}';
}

/// Brain messages answered today, per model (to see what uses up the free limit).
final Map<String, int> usageToday = {};
/// Tries Google said no to today (limit used up, model gone…): she then tries
/// the next model, so one message can make several of these.
int refusedToday = 0;
String _usageDay = '';

bool _usageLoaded = false;

Future<void> _countUse(String model, {bool answered = true}) async {
  final now = DateTime.now().toUtc().subtract(const Duration(hours: 8)); // Google's day starts at midnight Pacific
  final day = '${now.year}-${now.month}-${now.day}';
  if (!_usageLoaded) {
    _usageLoaded = true;
    try {
      final j = jsonDecode(await Store.getString('brainUsage') ?? '{}') as Map<String, dynamic>;
      if (j['day'] == day) {
        _usageDay = day;
        usageToday.addAll((j['m'] as Map? ?? {}).map((k, v) => MapEntry('$k', (v as num).toInt())));
        refusedToday = (j['x'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {}
  }
  if (day != _usageDay) {
    _usageDay = day;
    usageToday.clear();
    refusedToday = 0;
  }
  if (answered) {
    usageToday[model] = (usageToday[model] ?? 0) + 1;
  } else {
    refusedToday++;
  }
  try {
    await Store.setString('brainUsage', jsonEncode({'day': day, 'm': usageToday, 'x': refusedToday}));
  } catch (_) {}
}

Duration? _retryDelay(Map<String, dynamic> data) => retryDelayOf(data);

/// How long Google says to wait ("retryDelay": "23s"), or null.
Duration? retryDelayOf(Map<String, dynamic> data) {
  for (final d in (data['error']?['details'] as List? ?? const [])) {
    final v = d is Map ? d['retryDelay'] : null;
    final secs = double.tryParse('${v ?? ''}'.replaceAll('s', ''));
    if (secs != null) return Duration(milliseconds: (secs * 1000).round());
  }
  return null;
}

/// "Watch with me": a short reaction to a picture of Hiro's screen.
/// Returns null if there's nothing worth saying.
Future<String?> reactToScreen(Settings settings, Uint8List jpeg, String app, List<String> recent) async {
  if (settings.key.isEmpty) return null;
  final system = (
    stable: 'You are Yura, Hiro\'s cute tsundere AI friend (proud, a bit sharp, secretly caring; no *actions*, only words), watching his phone screen with him. '
        'React like a friend sitting next to him: one short line (max 14 words), playful, natural, sometimes a question. '
        'Comment on what is happening (anime scene, reel, video). Never read out private info. '
        'If nothing interesting changed, or it is a menu, ad, keyboard or private content, reply exactly: SKIP. '
        'Do not repeat these recent lines: ${recent.join(' | ')}',
    context: 'App: $app',
  );
  try {
    final body = geminiBody(settings.model, system, [(role: 'hiro', text: 'React to this.')]);
    final last = (body['contents'] as List).last as Map<String, dynamic>;
    last['parts'] = [
      {'text': 'This is what is on my screen right now. React in one short line, or SKIP.'},
      {
        'inlineData': {'mimeType': 'image/jpeg', 'data': base64Encode(jpeg)}
      },
    ];
    body['generationConfig']['maxOutputTokens'] = 60;
    await _countUse('${settings.model} (watch with me)');
    final (status, data) = await _post('$_geminiBase/models/${Uri.encodeComponent(settings.model)}:generateContent', {'x-goog-api-key': settings.key}, body);
    if (status != 200) return null;
    final parts = ((data['candidates'] as List?)?.firstOrNull?['content']?['parts'] as List?) ?? const [];
    final text = parts.where((p) => p['text'] != null && p['thought'] != true).map((p) => p['text']).join().trim();
    if (text.isEmpty || text.toUpperCase().startsWith('SKIP')) return null;
    return text.replaceAll(RegExp(r'^\[\[[^\]]*\]\]\s*'), '').trim();
  } catch (_) {
    return null;
  }
}

/// Sends one tiny real message, for the "Test my brain" button.
/// Returns null when it works, otherwise Google's own explanation.
Future<String?> testGemini(Settings settings) async {
  try {
    await _geminiAuto(settings, (stable: 'Reply with one word.', context: ''), [(role: 'hiro', text: 'Say hi')], search: false);
    return null;
  } on BrainError catch (e) {
    return '${e.kind}: ${e.message}';
  } catch (e) {
    return '$e';
  }
}

/// Checks a Gemini key cheaply (lists models; doesn't use the daily message limit).
Future<bool> checkGeminiKey(String key) async {
  try {
    final res = await http.get(Uri.parse('$_geminiBase/models?pageSize=5'), headers: {'x-goog-api-key': key}).timeout(const Duration(seconds: 20));
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/* ---------------- Claude (paid, for later) ---------------- */
// Raw HTTP to the Messages API. Each request sends a fresh text-only history
// (no thinking blocks echoed back), so the time/weather context can change safely.
Future<String> _claude(String key, String model, String effort, ({String stable, String context}) system, List<Turn> history) async {
  final msgs = [for (final t in history) {'role': t.role == 'hiro' ? 'user' : 'assistant', 'content': t.text}];
  while (msgs.isNotEmpty && msgs.first['role'] != 'user') {
    msgs.removeAt(0);
  }
  final body = <String, dynamic>{
    'model': model,
    'max_tokens': 16000,
    'system': [
      {'type': 'text', 'text': system.stable, 'cache_control': {'type': 'ephemeral'}}, // cached: cheaper repeats
      {'type': 'text', 'text': system.context},
    ],
    'messages': msgs,
    'output_config': {'effort': effort}, // thinking is always on for these models; effort sets how much
  };
  final headers = {
    'x-api-key': key,
    'anthropic-version': '2026-10-21',
    'anthropic-dangerous-direct-browser-access': 'true',
  };
  // If a safety classifier declines, the API retries on a fallback model inside the same call.
  if (!model.contains('haiku')) {
    body['fallbacks'] = 'default';
    headers['anthropic-beta'] = 'server-side-fallback-2026-07-01';
  }
  final (status, data) = await _post('https://api.anthropic.com/v1/messages', headers, body);
  if (status != 200) {
    final msg = '${data['error']?['message'] ?? 'HTTP $status'}';
    final type = '${data['error']?['type'] ?? ''}';
    if (status == 401 || status == 403 || type == 'authentication_error' || type == 'permission_error') throw BrainError('badkey', msg);
    if (status == 429 || type == 'rate_limit_error') throw BrainError('quota', msg);
    if (status == 529 || status >= 500 || type == 'overloaded_error') throw BrainError('busy', msg);
    if (status == 404 || type == 'not_found_error') throw BrainError('model', msg);
    if (RegExp('credit balance|billing|purchase credits', caseSensitive: false).hasMatch(msg)) throw BrainError('credits', msg);
    throw BrainError('other', msg);
  }
  // Check why it stopped before reading the content.
  if (data['stop_reason'] == 'refusal') throw BrainError('blocked', '${data['stop_details']?['explanation'] ?? ''}');
  final text = ((data['content'] as List?) ?? const []).where((b) => b['type'] == 'text').map((b) => b['text']).join().trim();
  if (text.isEmpty) throw BrainError('empty');
  return text;
}

Future<(int, Map<String, dynamic>)> _post(String url, Map<String, String> headers, Map<String, dynamic> body) async {
  for (var round = 0;; round++) {
    try {
      final res = await _client
          .post(Uri.parse(url), headers: {'content-type': 'application/json', ...headers}, body: jsonEncode(body))
          .timeout(const Duration(seconds: 25));
      Map<String, dynamic> data = {};
      try {
        data = Map<String, dynamic>.from(jsonDecode(utf8.decode(res.bodyBytes)));
      } catch (_) {}
      return (res.statusCode, data);
    } on TimeoutException {
      throw BrainError('busy', 'timeout');
    } catch (e) {
      // A dropped connection: try once more before calling it offline.
      if (round == 0) {
        await Future.delayed(const Duration(milliseconds: 1500));
        continue;
      }
      throw BrainError('offline', '$e');
    }
  }
}

/* ---------------- Demo brain (no key yet) ---------------- */
// A few scripted answers so Hiro can try the app before adding his free key.
String demoReply(String said0, String context) {
  final said = said0.toLowerCase();
  final at = RegExp(r'currently in: ([^.]+)\.').firstMatch(context)?.group(1) ?? '';
  final here = at.contains('garden') ? 'garden' : at.contains('cafe') ? 'cafe' : 'room';
  final places = (RegExp(r'place=<([^>]+)>').allMatches(context).lastOrNull?.group(1) ?? 'room').split('|');
  String line(String mode, String mood, String place, String text) => '[[mode=$mode; mood=$mood; place=$place]]\n$text';

  if (RegExp(r'sad|tired|exhausted|stress|bad day|upset|lonely').hasMatch(said)) {
    return line('normal', 'gentle', here, "Hey… come here. You don't have to be strong all the time, Hiro. Tell me what happened. I'm listening.");
  }
  if (RegExp(r'roast|make fun of me|tease me').hasMatch(said)) {
    return line('roast', 'laugh', here, 'Roast you? Hiro, you opened YouTube "for research" six times today. Your business will be the best-informed one in Bhutan. Eventually.');
  }
  if (RegExp(r'coffee|caf[eé]|tea\b|hungry|snack').hasMatch(said)) {
    return places.contains('cafe')
        ? line('normal', 'happy', 'cafe', "Coffee date? Fine… but you're paying, Hiro. Look, you can see the dzong from here.")
        : line('normal', 'tease', here, 'Humph, the café only opens in the evening, Hiro. How about a walk in the garden instead?');
  }
  if (RegExp(r'walk|garden|outside|go out|bored').hasMatch(said)) {
    return line('normal', 'happy', 'garden', 'A walk? Okay! The garden is so pretty right now. Come on, before you change your mind.');
  }
  final open = RegExp(r'open (\w+)').firstMatch(said);
  if (open != null) return line('normal', 'neutral', here, '[[open app=${open.group(1)}]]\nOpening ${open.group(1)}!');
  final rem = RegExp(r'remind me in (\d+) ?(min|minute|minutes|hour|hours)s? (?:to )?(.+)').firstMatch(said);
  if (rem != null) {
    return line('normal', 'neutral', here, '[[remind at=in ${rem.group(1)} ${rem.group(2)} | ${rem.group(3)}]]\nOkay! I\'ll remind you in ${rem.group(1)} ${rem.group(2)}.');
  }
  if (said.contains('plan my day')) {
    return line('normal', 'happy', here,
        '[[task add=Work on the business pitch | today | 10:00]]\n[[task add=Lunch break | today | 13:00]]\n[[task add=Learn one marketing lesson | today | 16:00]]\nHere\'s a simple plan for today. Tell me what else you need to do!');
  }
  if (RegExp(r'teach|learn|explain').hasMatch(said)) {
    return line('teacher', 'neutral', here,
        'Great choice! Lesson one of marketing:\n- **Know your customer**: who exactly are you selling to?\n- **Know their problem**: what keeps them up at night?\n- **Show your solution**: why you, not someone else?\n\nQuick question: who is your ideal customer?');
  }
  if (RegExp(r'business|project|startup').hasMatch(said)) {
    return line('business', 'serious', here, 'Sure thing, Boss. What are we working on today: the plan, the pitch, or the numbers?');
  }
  return line('normal', 'tease', here,
      'This is only my demo brain, Hiro, so I know just a few tricks. Try "roast me", "let\'s go for a walk", "open YouTube", "remind me in 1 minute to drink water", or "plan my day". Add your free Gemini key in Settings to talk to the real me!');
}

/* ---------------- Offline helper (no internet) ---------------- */
// When the internet is gone, Yura can still do simple things on the phone.
// `context` is her normal RIGHT NOW block (time, place, plan, reminders).
String offlineReply(String said0, String context) => helperReply(said0, context, offline: true)!;

/// Her small built-in helper (no brain needed). With offline=false it only
/// answers clear commands and returns null for everything else.
String? helperReply(String said0, String context, {required bool offline}) {
  final said = said0.toLowerCase().trim().replaceAll(RegExp(r'[.!?]+$'), '');
  final at = RegExp(r'currently in: ([^.]+)\.').firstMatch(context)?.group(1) ?? '';
  final here = at.contains('garden') ? 'garden' : at.contains('cafe') ? 'cafe' : 'room';
  String line(String mood, String text) => '[[mode=normal; mood=$mood; place=$here]]\n$text';
  final offlineNote = offline ? " (I'm offline, but alarms always work.)" : '';

  final open = RegExp(r'^(?:please )?(?:open|launch|start) (?:the )?(.+?)(?: app)?$').firstMatch(said);
  if (open != null) return line('neutral', '[[open app=${open.group(1)}]]\nOpening ${open.group(1)}.');

  final remIn = RegExp(r'remind me in (\d+) ?(min|mins|minute|minutes|hour|hours)s? (?:to )?(.+)').firstMatch(said);
  if (remIn != null) {
    return line('neutral', '[[remind at=in ${remIn.group(1)} ${remIn.group(2)} | ${remIn.group(3)}]]\nOkay, I\'ll remind you.$offlineNote');
  }
  final remAt = RegExp(r'remind me (?:at|by) (\d{1,2}(?::\d{2})?\s?(?:am|pm)?)(?: (tomorrow|today))? (?:to )?(.+)').firstMatch(said);
  if (remAt != null) {
    return line('neutral', '[[remind at=${remAt.group(2) ?? 'today'} ${remAt.group(1)!.replaceAll(' ', '')} | ${remAt.group(3)}]]\nReminder set.$offlineNote');
  }
  final add = RegExp(r'(?:add|put) (.+?) (?:to|on|in) (?:my )?(?:plan|list|tasks?|to-?do)(?: for (today|tomorrow))?').firstMatch(said);
  if (add != null) return line('neutral', '[[task add=${add.group(1)} | ${add.group(2) ?? 'today'}]]\nAdded to your plan.');

  if (RegExp(r"what'?s on my (plan|list)|my plan|my tasks|what do i have").hasMatch(said)) {
    final plan = RegExp(r"HIRO'S PLAN \(tasks\)\n([\s\S]*?)\n\n").firstMatch(context)?.group(1) ?? '(empty)';
    final open = plan.split('\n').where((l) => l.contains('[open]')).map((l) => '- ${l.replaceAll(RegExp(r'^\d+\. \[open\] '), '')}').toList();
    return line('neutral', open.isEmpty ? 'Your plan is empty right now.' : "Here's your plan:\n${open.join('\n')}");
  }
  if (RegExp(r'what time|the time|what day|the date|today.?s date').hasMatch(said)) {
    final t = RegExp(r'Time: ([^.]+)\.').firstMatch(context)?.group(1) ?? '';
    return line('neutral', "It's $t.");
  }
  if (RegExp(r'where am i|my location|which town|which city').hasMatch(said)) {
    final where = RegExp(r'Hiro is in: ([^\n(]+)').firstMatch(context)?.group(1)?.trim();
    return line('neutral', where == null ? "I don't know where you are yet. Turn on location for me in Settings." : "You're in $where (from your phone's GPS).");
  }
  if (RegExp(r'rest now|^(bye|stop|good ?night)').hasMatch(said)) return line('gentle', 'Okay, resting. Call me when you need me.');
  if (!offline) return null;
  const off = "I'm offline right now, so I can only do simple things";
  if (RegExp(r'^(hi|hey|hello)\b').hasMatch(said)) return line('happy', 'Hi Hiro! $off: alarms, your plan, opening apps, the time, and where you are.');
  return line('gentle',
      "$off. I can open apps, set reminders, add to your plan, tell you the time and where you are. Everything else needs the internet, so try again when you're back online.");
}
