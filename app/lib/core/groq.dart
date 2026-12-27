// Groq: Yura's free backup brain, ears and voice (one free key from console.groq.com).
//   chat   → fast open models (each has its own free daily limit, so when one
//            runs out she moves to the next)
//   search → Groq's "compound" models look things up on the web (only used
//            when Gemini's Google Search is out)
//   ears   → Whisper writes down Hiro's voice message (saves Gemini messages)
//   voice  → Orpheus, a natural voice (small free daily limit)
part of 'brain.dart';

const _groqBase = 'https://api.groq.com/openai/v1';

/// Chat models, best first. Only the ones this key can use are tried.
/// Everyday chat starts on the quickest one (llama answers straight away);
/// hard questions start on gpt-oss, which thinks a moment first (see [wantsDeepThink]).
const groqChatModels = [
  'llama-3.3-70b-versatile',
  'openai/gpt-oss-120b',
  'qwen/qwen3-32b',
  'openai/gpt-oss-20b',
  'meta-llama/llama-4-maverick-17b-128e-instruct',
  'meta-llama/llama-4-scout-17b-16e-instruct',
  'llama-3.1-8b-instant',
];
const groqSearchModels = ['groq/compound', 'groq/compound-mini'];

/// Female Orpheus voices.
const groqVoices = {'hannah': 'Hannah · warm', 'autumn': 'Autumn · bright', 'diana': 'Diana · calm'};

/// Her sounds: what she writes, the tags Groq's voice may turn into a real sound,
/// and a line to try each one with. Hiro picks the ones that sound real.
typedef GroqSound = ({String name, String writes, List<String> tags, String line});
const groqSoundList = <String, GroqSound>{
  'laugh': (name: 'Laugh', writes: 'Haha', tags: ['[laugh]', '<laugh>'], line: 'Okay, that was actually funny.'),
  'giggle': (name: 'Giggle', writes: 'Hehe', tags: ['[giggle]', '<chuckle>'], line: "You're so silly, Hiro."),
  'humph': (name: 'Humph', writes: 'Humph', tags: ['[scoff]', '[huff]'], line: "It's not like I care or anything."),
  'sigh': (name: 'Sigh', writes: 'Haah…', tags: ['[sigh]', '<sigh>'], line: "Fine, I'll do it."),
  'yawn': (name: 'Yawn', writes: 'Hwaaah…', tags: ['[yawn]', '<yawn>'], line: "I'm getting so sleepy."),
  'gasp': (name: 'Gasp', writes: 'Eh?!', tags: ['[gasp]', '<gasp>'], line: 'No way, really?'),
  'groan': (name: 'Groan', writes: 'Ugh', tags: ['[groan]', '<groan>'], line: 'Not this again.'),
  'sniff': (name: 'Sniffle', writes: 'Sniff…', tags: ['[sniffle]', '<sniffle>'], line: "That's so sad."),
  'cough': (name: 'Ahem', writes: 'Ahem', tags: ['[cough]', '<cough>'], line: 'Excuse me, Hiro.'),
};
final _soundWords = <String, RegExp>{
  'laugh': RegExp(r'\b(?:a?ha(?:ha)+|lol)\b[!.~]*', caseSensitive: false),
  'giggle': RegExp(r'\b(?:he(?:he)+|fufu|ufufu)\b[!.~]*', caseSensitive: false),
  'humph': RegExp(r'\b(?:humph|hmph|hmpf)\b[!.~]*', caseSensitive: false),
  'sigh': RegExp(r'\bhaa+h?\b[….~]*', caseSensitive: false),
  'yawn': RegExp(r'\bhwaa+h?\b[….~]*', caseSensitive: false),
  'gasp': RegExp(r'\beh\?!', caseSensitive: false),
  'groan': RegExp(r'\bu+g+h+\b[!.~]*', caseSensitive: false),
  'sniff': RegExp(r'\bsniff\b[….~]*', caseSensitive: false),
  'cough': RegExp(r'\bahem\b[!.~]*', caseSensitive: false),
};

/// Swap the sounds she wrote for the tags Hiro picked, so Groq's voice laughs,
/// sighs or huffs for real instead of reading the word.
String withSounds(String text, Map<String, String> chosen) {
  var t = text;
  chosen.forEach((sound, tag) {
    final re = _soundWords[sound];
    if (re != null && tag.isNotEmpty) t = t.replaceAll(re, '$tag ');
  });
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}

List<String>? _groqList;
DateTime _groqListAt = DateTime(2000);
final Map<String, DateTime> _groqResting = {};

Future<List<String>> _groqAvailable(String key) async {
  if (_groqList == null || DateTime.now().difference(_groqListAt).inHours >= 6) {
    try {
      final res = await _client.get(Uri.parse('$_groqBase/models'), headers: {'authorization': 'Bearer $key'}).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final data = (jsonDecode(utf8.decode(res.bodyBytes))['data'] as List?) ?? const [];
        final ids = data.map((m) => '${m['id']}').toList();
        if (ids.isNotEmpty) {
          _groqList = ids;
          _groqListAt = DateTime.now();
        }
      } else if (res.statusCode == 401) {
        throw BrainError('badkey', 'Groq: key not accepted');
      }
    } on BrainError {
      rethrow;
    } catch (_) {/* offline or slow: try the usual names */}
  }
  return _groqList ?? const [];
}

/// "try again in 2m3.5s" / retry-after header → how long to rest.
Duration? _groqWait(http.Response res, String msg) {
  final h = int.tryParse(res.headers['retry-after'] ?? '');
  if (h != null) return Duration(seconds: h);
  final m = RegExp(r'try again in (?:(\d+)h)?(?:(\d+)m)?(?:([\d.]+)s)?').firstMatch(msg);
  if (m == null) return null;
  final secs = int.parse(m.group(1) ?? '0') * 3600 + int.parse(m.group(2) ?? '0') * 60 + (double.tryParse(m.group(3) ?? '0') ?? 0).ceil();
  return secs > 0 ? Duration(seconds: secs) : null;
}

/// Hiro's message needs fresh facts from the web (prices, scores, "latest"…).
bool wantsSearch(String text) => RegExp(
      r"\b(search|google|look (it )?up|find out|research|latest|newest|recent(ly)?|right now|currently|today'?s|this (week|month|year)|price|prices|cost|how much is|exchange rate|rate of|stock|bitcoin|crypto|score|who won|did .{1,30} win|match|tournament|election|happened|release date|come out|coming out|new (episode|season|movie|phone|iphone|update)|trailer|is it true|open now|near me|202[6-9])\b",
      caseSensitive: false,
    ).hasMatch(text);

/// Plain news ("what's the news", "Bhutan news"): the free news feeds are enough.
bool wantsNews(String text) =>
    RegExp(r"\b(news|headlines|what'?s happening|morning brief)\b", caseSensitive: false).hasMatch(text) &&
    !RegExp(r'\b(news|headlines)\s+(about|on|regarding|of)\s+(?!(the\s+)?(world|bhutan|tech|technology|today)\b)', caseSensitive: false).hasMatch(text);

/// Questions worth a moment of real thinking (maths, plans, explanations, code).
bool wantsDeepThink(String text) =>
    text.length > 220 ||
    RegExp(
      r"\b(calculate|solve|math|equation|percent|explain|why (does|do|is|are|did)|how (does|do|can|would) .{1,40} work|step by step|plan (for|my|a)|compare|difference between|pros and cons|analy[sz]e|code|program|debug|essay|summari[sz]e|translate|proof|formula|budget|schedule)\b|\d+\s*[-+*/x×÷^]\s*\d+",
      caseSensitive: false,
    ).hasMatch(text);

Future<String> _groq(Settings settings, ({String stable, String context}) system, List<Turn> history, {bool search = false, void Function(String soFar)? onText}) async {
  final key = settings.groqKey;
  final have = await _groqAvailable(key);
  final deep = !search && history.isNotEmpty && wantsDeepThink(history.last.text);
  final wanted = search ? groqSearchModels : deep ? ['openai/gpt-oss-120b', ...groqChatModels.where((m) => m != 'openai/gpt-oss-120b')] : groqChatModels;
  final models = have.isEmpty ? wanted : wanted.where(have.contains).toList();
  BrainError? last;
  final started = DateTime.now();
  for (final m in models) {
    if (_groqResting[m]?.isAfter(DateTime.now()) ?? false) continue;
    if (DateTime.now().difference(started).inSeconds > 60) break;
    try {
      final reply = await _groqOnce(key, m, system, history, search: search, onText: onText);
      unawaited(_countUse('groq ${m.split('/').last}'));
      return reply;
    } on BrainError catch (e) {
      last = e;
      if (e.kind == 'badkey' || e.kind == 'offline') rethrow;
      _groqResting[m] = DateTime.now().add(e.retryAfter ?? (e.kind == 'quota' ? const Duration(hours: 1) : const Duration(minutes: 10)));
    }
  }
  throw last ?? BrainError('busy', 'Groq: all models are resting');
}

/// One answer from one model. With [onText] it streams: [onText] gets the reply
/// so far as it is written, so she can start talking after the first sentence.
Future<String> _groqOnce(String key, String model, ({String stable, String context}) system, List<Turn> history,
    {bool search = false, void Function(String soFar)? onText}) async {
  final body = <String, dynamic>{
    'model': model,
    'messages': [
      {'role': 'system', 'content': '${system.stable}\n\n${system.context}'},
      for (final t in history) {'role': t.role == 'hiro' ? 'user' : 'assistant', 'content': t.text},
    ],
    'temperature': 0.8,
    'max_completion_tokens': 1200,
    if (model.startsWith('openai/gpt-oss')) 'reasoning_effort': 'low',
    if (model.startsWith('qwen/')) 'reasoning_format': 'hidden',
  };
  // A stuck model is left quickly for the next one (searching the web takes longer).
  final wait = Duration(seconds: search ? 25 : 10);
  final headers = {'authorization': 'Bearer $key', 'content-type': 'application/json'};
  if (onText != null) {
    body['stream'] = true;
    final req = http.Request('POST', Uri.parse('$_groqBase/chat/completions'))
      ..headers.addAll(headers)
      ..body = jsonEncode(body);
    http.StreamedResponse sr;
    try {
      sr = await _client.send(req).timeout(wait);
    } on TimeoutException {
      throw BrainError('busy', 'Groq $model: too slow');
    } catch (e) {
      throw BrainError('offline', '$e');
    }
    if (sr.statusCode != 200) throw _groqError(await http.Response.fromStream(sr), model);
    final buf = StringBuffer();
    try {
      // Each piece arrives as "data: {...}"; a long silence means it got stuck.
      await for (final line in sr.stream.transform(utf8.decoder).transform(const LineSplitter()).timeout(wait)) {
        if (!line.startsWith('data:')) continue;
        final d = line.substring(5).trim();
        if (d == '[DONE]') break;
        try {
          final c = (jsonDecode(d) as Map)['choices']?[0]?['delta']?['content'];
          if (c is String && c.isNotEmpty) {
            buf.write(c);
            onText(_noThink(buf.toString()));
          }
        } catch (_) {}
      }
    } on TimeoutException {
      throw BrainError('busy', 'Groq $model: too slow');
    } catch (e) {
      throw BrainError('busy', 'Groq $model: $e');
    }
    final content = _noThink(buf.toString()).trim();
    if (content.isEmpty) throw BrainError('empty', 'Groq $model: empty reply');
    return content;
  }
  http.Response res;
  try {
    res = await _client.post(Uri.parse('$_groqBase/chat/completions'), headers: headers, body: jsonEncode(body)).timeout(wait);
  } on TimeoutException {
    throw BrainError('busy', 'Groq $model: too slow');
  } catch (e) {
    throw BrainError('offline', '$e');
  }
  if (res.statusCode != 200) throw _groqError(res, model);
  Map<String, dynamic> data = const {};
  try {
    data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  } catch (_) {}
  final content = _noThink('${data['choices']?[0]?['message']?['content'] ?? ''}').trim();
  if (content.isEmpty) throw BrainError('empty', 'Groq $model: empty reply');
  return content;
}

/// Hidden thinking (`<think>…</think>`) is not part of her answer.
String _noThink(String t) {
  t = t.replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '');
  final open = t.indexOf('<think>');
  return open < 0 ? t : t.substring(0, open);
}

BrainError _groqError(http.Response res, String model) {
  Map<String, dynamic> data = const {};
  try {
    data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  } catch (_) {}
  final msg = '${data['error']?['message'] ?? 'HTTP ${res.statusCode}'}';
  final code = '${data['error']?['code'] ?? ''}';
  return switch (res.statusCode) {
    401 || 403 when !msg.toLowerCase().contains('terms') => BrainError('badkey', 'Groq: $msg'),
    429 => BrainError('quota', 'Groq $model: $msg', _groqWait(res, msg)),
    404 => BrainError('model', 'Groq $model: $msg'),
    _ when code.contains('model') || msg.toLowerCase().contains('decommissioned') => BrainError('model', 'Groq $model: $msg'),
    _ when res.statusCode >= 500 => BrainError('busy', 'Groq $model: $msg'),
    _ => BrainError('other', 'Groq $model: $msg'),
  };
}

/// Groq models that can see pictures (camera mode).
const groqVisionModels = ['meta-llama/llama-4-scout-17b-16e-instruct', 'meta-llama/llama-4-maverick-17b-128e-instruct'];

/// Eyes: she looks at a camera picture with Hiro's last message.
Future<String> groqSee(Settings settings, ({String stable, String context}) system, List<Turn> history, Uint8List jpeg) async {
  BrainError? last;
  for (final m in groqVisionModels) {
    if (_groqResting[m]?.isAfter(DateTime.now()) ?? false) continue;
    final body = <String, dynamic>{
      'model': m,
      'messages': [
        {'role': 'system', 'content': '${system.stable}\n\n${system.context}'},
        for (final (i, t) in history.indexed)
          if (i == history.length - 1 && t.role == 'hiro')
            {
              'role': 'user',
              'content': [
                {'type': 'text', 'text': t.text},
                {
                  'type': 'image_url',
                  'image_url': {'url': 'data:image/jpeg;base64,${base64Encode(jpeg)}'}
                },
              ],
            }
          else
            {'role': t.role == 'hiro' ? 'user' : 'assistant', 'content': t.text},
      ],
      'temperature': 0.8,
      'max_completion_tokens': 600,
    };
    try {
      final res = await _client
          .post(Uri.parse('$_groqBase/chat/completions'), headers: {'authorization': 'Bearer ${settings.groqKey}', 'content-type': 'application/json'}, body: jsonEncode(body))
          .timeout(const Duration(seconds: 15));
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if (res.statusCode != 200) {
        final msg = '${data['error']?['message'] ?? 'HTTP ${res.statusCode}'}';
        if (res.statusCode == 401) throw BrainError('badkey', 'Groq: $msg');
        last = BrainError(res.statusCode == 429 ? 'quota' : 'model', 'Groq $m: $msg', res.statusCode == 429 ? _groqWait(res, msg) : null);
        _groqResting[m] = DateTime.now().add(last.retryAfter ?? const Duration(minutes: 10));
        continue;
      }
      final text = '${data['choices']?[0]?['message']?['content'] ?? ''}'.trim();
      if (text.isEmpty) throw BrainError('empty', 'Groq $m: empty reply');
      unawaited(_countUse('groq ${m.split('/').last} (camera)'));
      return text;
    } on BrainError catch (e) {
      if (e.kind == 'badkey') rethrow;
      last = e;
    } on TimeoutException {
      last = BrainError('busy', 'Groq $m: too slow');
    } catch (e) {
      last = BrainError('offline', '$e');
    }
  }
  throw last ?? BrainError('busy', 'Groq eyes are resting');
}

/// Ears: Whisper writes down Hiro's voice message. Null if it couldn't.
/// Quick model first, the other one when it rests (each has its own free limit).
/// [nameOnly]: just a check for her name ("Hey Yura") (counted separately).
Future<String?> groqHear(Settings settings, Uint8List wav, {String hints = '', bool nameOnly = false}) async {
  if (settings.groqKey.isEmpty) return null;
  // Her name: the quick model first. What he says to her: the most accurate
  // one first (better with his accent). Each takes over when the other rests,
  // and when one hears nothing the other gets one more try.
  final models = nameOnly ? const ['whisper-large-v3-turbo', 'whisper-large-v3'] : const ['whisper-large-v3', 'whisper-large-v3-turbo'];
  String? heard;
  final prompt = nameOnly ? 'Yura, Hiro.' : 'Hiro talking to Yura (his assistant), English with a Bhutanese accent, some Dzongkha. $hints';
  for (final model in models) {
    if (_groqResting[model]?.isAfter(DateTime.now()) ?? false) continue;
    try {
      // English first: with his accent Whisper sometimes guesses Hindi or
      // Nepali for English and writes it in that script.
      final j = await _whisper(settings, model, wav, prompt, lang: 'en');
      if (j == null) continue;
      unawaited(_countUse(nameOnly ? 'groq name check' : 'groq ears'));
      heard = realSpeech(j, strict: nameOnly);
      // Unsure in English? He may have spoken another language (Hindi,
      // Nepali, Korean…): one more listen in whatever language it was, and the
      // surer of the two wins (her brain understands any language).
      if (!nameOnly && heard.isNotEmpty && _sureness(j) < -0.55) {
        final any = await _whisper(settings, model, wav, '');
        if (any != null) {
          final other = realSpeech(any);
          final lang = '${any['language'] ?? ''}'.toLowerCase();
          if (other.isNotEmpty && !lang.startsWith('en') && _sureness(any) > _sureness(j) + 0.15) heard = other;
        }
      }
      if (heard.isNotEmpty || nameOnly) return heard;
    } catch (_) {
      return heard; // offline: Gemini (or the phone) listens instead
    }
  }
  return heard;
}

/// How sure Whisper was overall (average log-probability; near 0 = sure).
double _sureness(Map j) {
  final segs = (j['segments'] as List?) ?? const [];
  if (segs.isEmpty) return 0;
  var sum = 0.0;
  for (final s in segs) {
    sum += ((s as Map)['avg_logprob'] as num?)?.toDouble() ?? -1;
  }
  return sum / segs.length;
}

/// One listen with Whisper. [lang]: null = it works out the language itself.
/// Null when that model is resting (its free limit) or failed.
Future<Map?> _whisper(Settings settings, String model, Uint8List wav, String prompt, {String? lang}) async {
  final req = http.MultipartRequest('POST', Uri.parse('$_groqBase/audio/transcriptions'))
    ..headers['authorization'] = 'Bearer ${settings.groqKey}'
    ..fields['model'] = model
    ..fields['response_format'] = 'verbose_json'
    ..fields['temperature'] = '0'
    ..files.add(http.MultipartFile.fromBytes('file', wav, filename: 'hiro.wav'));
  if (lang != null) req.fields['language'] = lang;
  if (prompt.isNotEmpty) req.fields['prompt'] = prompt;
  final res = await http.Response.fromStream(await _client.send(req).timeout(const Duration(seconds: 15)));
  if (res.statusCode == 429) {
    _groqResting[model] = DateTime.now().add(_groqWait(res, res.body) ?? const Duration(hours: 1));
    return null;
  }
  if (res.statusCode != 200) {
    _groqResting[model] = DateTime.now().add(const Duration(minutes: 10));
    return null;
  }
  return jsonDecode(utf8.decode(res.bodyBytes)) as Map;
}

/// What Whisper heard, or '' when it was only noise: it reports how sure it is
/// that someone spoke, and on noise it tends to "hear" stock phrases.
String realSpeech(Map j, {bool strict = false}) {
  final text = '${j['text'] ?? ''}'.trim();
  if (text.isEmpty) return '';
  final segs = (j['segments'] as List?) ?? const [];
  if (segs.isNotEmpty) {
    // Whisper's own rule for silence (likely no speech AND an unsure guess),
    // plus wild guesses. Kept gentle: his accent makes Whisper less "sure"
    // of real words, and dropping what he said is worse than one odd guess.
    final voiced = segs.where((s) {
      final noSpeech = (s['no_speech_prob'] as num?)?.toDouble() ?? 0;
      final sure = (s['avg_logprob'] as num?)?.toDouble() ?? 0;
      final silent = noSpeech > 0.6 && sure < -1.0;
      return !silent && sure > (strict ? -1.6 : -2.0) && noSpeech < (strict ? 0.8 : 0.95);
    });
    if (voiced.isEmpty) return '';
  }
  // (Every language's letters count: Hindi, Nepali, Korean… are real speech too.)
  final plain = text.toLowerCase().replaceAll(RegExp(r"[^\p{L}\p{M}' ]", unicode: true), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  const noise = {
    'thank you', 'thanks', 'thank you very much', 'thanks for watching', 'thank you for watching', 'you', 'bye', 'bye bye', 'okay', 'oh',
    'yura hiro', 'hiro', 'subtitles by the amara org community', 'please subscribe', 'music', 'applause', 'laughter',
  };
  if (plain.isEmpty || noise.contains(plain) || plain.startsWith('hiro talking to yura')) return '';
  // Only the spelling-help words (from the hints she gives the ears): on a
  // stray sound the ears "hear" those, e.g. "Kuzuzangpo la" out of nowhere.
  const echo = {
    'kuzuzangpo', 'kuzu', 'zangpo', 'zampo', 'la', 'kadrinchey', 'kadrinche', 'thimphu', 'paro', 'boss', 'hiro', 'words',
    'dzongkha', 'some', 'english', 'with', 'a', 'bhutanese', 'accent', 'his', 'assistant',
  };
  if (plain.split(' ').every(echo.contains)) return '';
  return text;
}

/// Voice: Orpheus says one piece of text (WAV), or null → next voice.
/// Orpheus takes up to 200 letters at a time, so longer text goes in pieces.
class GroqVoice {
  DateTime? _restUntil;
  String lastProblem = '';
  bool get resting => _restUntil != null && DateTime.now().isBefore(_restUntil!);
  DateTime? get restUntil => resting ? _restUntil : null;

  static List<String> pieces(String text, {int max = 200}) {
    final out = <String>[];
    var rest = text.trim();
    while (rest.length > max) {
      var cut = rest.lastIndexOf(RegExp(r'[,;:]\s'), max);
      if (cut < max ~/ 3) cut = rest.lastIndexOf(' ', max);
      if (cut <= 0) cut = max;
      out.add(rest.substring(0, cut + 1).trim());
      rest = rest.substring(cut + 1).trim();
    }
    if (rest.isNotEmpty) out.add(rest);
    return out;
  }

  /// `trial`: just trying a sound in Settings; a refused tag doesn't make the voice rest.
  Future<Uint8List?> make(Settings s, String text, String mood, {String? voice, bool trial = false}) async {
    if (s.groqKey.isEmpty || resting || text.trim().isEmpty) return null;
    final pcm = <int>[];
    var rate = 24000;
    for (final p in pieces(trial ? text : withSounds(text, s.groqSounds))) {
      final direction = const {'happy': '[cheerful] ', 'laugh': '[cheerful] ', 'tease': '[cheerful] '}[mood] ?? '';
      try {
        final res = await _client
            .post(
              Uri.parse('$_groqBase/audio/speech'),
              headers: {'authorization': 'Bearer ${s.groqKey}', 'content-type': 'application/json'},
              body: jsonEncode({'model': 'canopylabs/orpheus-v1-english', 'voice': voice ?? s.groqVoice, 'input': '$direction$p', 'response_format': 'wav'}),
            )
            .timeout(const Duration(seconds: 30));
        if (res.statusCode != 200) {
          lastProblem = 'Groq voice: HTTP ${res.statusCode} ${res.body.length > 160 ? res.body.substring(0, 160) : res.body}';
          // Used up for today, or the voice's terms still need accepting in the Groq console.
          if (trial && res.statusCode != 429) return null;
          _restUntil = DateTime.now().add(res.statusCode == 429 ? (_groqWait(res, res.body) ?? const Duration(hours: 1)) : const Duration(minutes: 30));
          return null;
        }
        final wav = readWav(res.bodyBytes);
        if (wav == null) return null;
        rate = wav.rate;
        pcm.addAll(wav.pcm);
      } catch (e) {
        lastProblem = '$e';
        return null;
      }
    }
    unawaited(_countUse('groq voice'));
    lastProblem = '';
    return pcmToWav(Uint8List.fromList(pcm), rate: rate);
  }
}

/// The sound inside a WAV file (16-bit mono), so pieces can be joined.
({Uint8List pcm, int rate})? readWav(Uint8List b) {
  if (b.length < 44 || String.fromCharCodes(b.sublist(0, 4)) != 'RIFF') return null;
  final d = ByteData.sublistView(b);
  var rate = 24000;
  var i = 12;
  while (i + 8 <= b.length) {
    final id = String.fromCharCodes(b.sublist(i, i + 4));
    var size = d.getUint32(i + 4, Endian.little);
    if (id == 'fmt ') rate = d.getUint32(i + 12, Endian.little);
    if (id == 'data') {
      // Streamed WAVs may say "size unknown" (0 or 0xFFFFFFFF): take the rest.
      if (size == 0 || i + 8 + size > b.length) size = b.length - i - 8;
      return (pcm: Uint8List.sublistView(b, i + 8, i + 8 + size), rate: rate);
    }
    i += 8 + size + (size.isOdd ? 1 : 0);
  }
  return null;
}

/// Does Groq accept this key? (Offline: assume yes, it's checked again later.)
Future<bool> checkGroqKey(String key) async {
  try {
    final r = await _client.get(Uri.parse('$_groqBase/models'), headers: {'authorization': 'Bearer $key'}).timeout(const Duration(seconds: 15));
    return r.statusCode != 401 && r.statusCode != 403;
  } catch (_) {
    return true;
  }
}

/// One tiny message to Groq. Null when it answered, else the reason.
Future<String?> testGroq(Settings s) async {
  if (s.groqKey.isEmpty) return 'no Groq key';
  try {
    await _groq(s, (stable: 'You are a test. Reply with just: OK', context: ''), [(role: 'hiro', text: 'Say OK')]);
    return null;
  } on BrainError catch (e) {
    return '${e.kind}: ${e.message}';
  }
}
