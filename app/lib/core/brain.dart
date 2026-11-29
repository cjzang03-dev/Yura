// Yura's brain: Gemini (free, default) and Claude (paid, for later).
// think() uses the chosen brain and switches to the other one if it runs out.
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'settings.dart';

class BrainError implements Exception {
  final String kind; // nokey, badkey, region, quota, credits, busy, model, offline, blocked, empty, other
  final String message;
  BrainError(this.kind, [this.message = '']);
  @override
  String toString() => 'BrainError($kind): $message';
}

const claudeModels = {
  'claude-opus-5-5': 'Claude Opus 5.5 (smartest)',
  'claude-sonnet-5-5': 'Claude Sonnet 5.5 (cheaper)',
  'claude-haiku-5-5': 'Claude Haiku 5.5 (cheapest, fastest)',
};

typedef Turn = ({String role, String text}); // role: hiro | yura

Future<String> think({
  required Settings settings,
  required ({String stable, String context}) system,
  required List<Turn> history,
}) async {
  if (!settings.hasBrain) {
    await Future.delayed(const Duration(milliseconds: 600));
    return demoReply(history.isEmpty ? '' : history.last.text, system.context);
  }
  final order = settings.brain == 'claude' ? ['claude', 'gemini'] : ['gemini', 'claude'];
  final usable = order.where((b) => b == 'claude' ? settings.claudeKey.isNotEmpty : settings.key.isNotEmpty).toList();
  BrainError? first;
  for (final b in usable) {
    try {
      return b == 'claude'
          ? await _claude(settings.claudeKey, settings.claudeModel, settings.effort, system, history)
          : await _geminiAuto(settings, system, history);
    } on BrainError catch (e) {
      first ??= e;
      if (!const ['quota', 'credits', 'busy', 'badkey', 'model'].contains(e.kind)) rethrow;
    }
  }
  throw first ?? BrainError('nokey');
}

/* ---------------- Gemini (free) ---------------- */
/// Google retires models often. If the chosen one is gone, Yura asks Google
/// which models this key can use, picks the best free one, and remembers it.
/// (The caller saves settings when settings.model changed.)
// While her usual model is overloaded, she keeps using the backup that worked
// for a while, so each message doesn't wait for the busy one again.
String? _backup;
DateTime _backupUntil = DateTime(2000);
List<String>? _modelCache;
DateTime _modelCacheAt = DateTime(2000);

Future<List<String>> _models(String key) async {
  if (_modelCache == null || _modelCache!.isEmpty || DateTime.now().difference(_modelCacheAt).inHours >= 6) {
    _modelCache = await listGeminiModels(key);
    _modelCacheAt = DateTime.now();
  }
  return _modelCache!;
}

Future<String> _geminiAuto(Settings settings, ({String stable, String context}) system, List<Turn> history) async {
  const recoverable = ['model', 'busy', 'quota'];
  final b = _backup;
  if (b != null && DateTime.now().isBefore(_backupUntil)) {
    try {
      return await _gemini(settings.key, b, system, history);
    } on BrainError catch (e) {
      if (!recoverable.contains(e.kind)) rethrow;
      _backup = null;
    }
  }
  try {
    return await _gemini(settings.key, settings.model, system, history);
  } on BrainError catch (e) {
    if (!recoverable.contains(e.kind)) rethrow;
    // Borrow another model (each has its own free limit). A retired model is
    // replaced for good; a busy one is skipped for an hour.
    final others = rankGeminiModels((await _models(settings.key)).where((m) => m != settings.model && m != b).toList());
    for (final next in others.take(4)) {
      try {
        final reply = await _gemini(settings.key, next, system, history);
        if (e.kind == 'model') {
          settings.model = next;
        } else {
          _backup = next;
          _backupUntil = DateTime.now().add(const Duration(hours: 1));
        }
        return reply;
      } on BrainError catch (e3) {
        if (!recoverable.contains(e3.kind)) rethrow;
      }
    }
    rethrow;
  }
}

/// Forget the remembered backup (used by tests and when the key changes).
void resetBrainMemory() {
  _backup = null;
  _modelCache = null;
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
Map<String, dynamic> geminiBody(String model, ({String stable, String context}) system, List<Turn> history) {
  final body = <String, dynamic>{
    'systemInstruction': {
      'parts': [
        {'text': '${system.stable}\n\n${system.context}'}
      ]
    },
    'contents': geminiTurns(history),
    'generationConfig': <String, dynamic>{'temperature': 0.9, 'maxOutputTokens': 2048},
  };
  // Flash models answer faster when they skip deep thinking.
  if (model.contains('gemini-2.5-flash')) {
    body['generationConfig']['thinkingConfig'] = <String, dynamic>{'thinkingBudget': 0};
  } else if (model.contains('flash') && !model.contains('gemini-2')) {
    body['generationConfig']['thinkingConfig'] = <String, dynamic>{'thinkingLevel': 'low'};
  }
  return body;
}

Future<String> _gemini(String key, String model, ({String stable, String context}) system, List<Turn> history) async {
  final body = geminiBody(model, system, history);

  var (status, data) = await _post('$_geminiBase/models/${Uri.encodeComponent(model)}:generateContent', {'x-goog-api-key': key}, body);
  if (status == 400 && body['generationConfig']['thinkingConfig'] != null && '${data['error']?['message']}'.toLowerCase().contains('thinking')) {
    (body['generationConfig'] as Map).remove('thinkingConfig');
    (status, data) = await _post('$_geminiBase/models/${Uri.encodeComponent(model)}:generateContent', {'x-goog-api-key': key}, body);
  }
  if (status != 200) {
    final msg = '${data['error']?['message'] ?? 'HTTP $status'}';
    if (status == 429) throw BrainError('quota', msg);
    if (msg.toLowerCase().contains('location is not supported')) throw BrainError('region', msg);
    if (status == 404) throw BrainError('model', msg);
    if ((status == 400 && msg.toLowerCase().contains('api key')) || status == 403) throw BrainError('badkey', msg);
    if (status >= 500) throw BrainError('busy', msg);
    throw BrainError('other', msg);
  }
  final cand = (data['candidates'] as List?)?.firstOrNull;
  final parts = (cand?['content']?['parts'] as List?) ?? const [];
  final text = parts.where((p) => p['text'] != null && p['thought'] != true).map((p) => p['text']).join().trim();
  if (text.isEmpty) {
    if (cand?['finishReason'] == 'SAFETY' || data['promptFeedback']?['blockReason'] != null) throw BrainError('blocked');
    throw BrainError('empty');
  }
  return text;
}

/// Sends one tiny real message, for the "Test my brain" button.
/// Returns null when it works, otherwise Google's own explanation.
Future<String?> testGemini(Settings settings) async {
  try {
    await _geminiAuto(settings, (stable: 'Reply with one word.', context: ''), [(role: 'hiro', text: 'Say hi')]);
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
  try {
    final res = await http
        .post(Uri.parse(url), headers: {'content-type': 'application/json', ...headers}, body: jsonEncode(body))
        .timeout(const Duration(seconds: 90));
    Map<String, dynamic> data = {};
    try {
      data = Map<String, dynamic>.from(jsonDecode(utf8.decode(res.bodyBytes)));
    } catch (_) {}
    return (res.statusCode, data);
  } on TimeoutException {
    throw BrainError('busy', 'timeout');
  } catch (e) {
    throw BrainError('offline', '$e');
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
String offlineReply(String said0, String context) {
  final said = said0.toLowerCase().trim();
  final at = RegExp(r'currently in: ([^.]+)\.').firstMatch(context)?.group(1) ?? '';
  final here = at.contains('garden') ? 'garden' : at.contains('cafe') ? 'cafe' : 'room';
  String line(String mood, String text) => '[[mode=normal; mood=$mood; place=$here]]\n$text';
  const offline = "I'm offline right now, so I can only do simple things";

  final open = RegExp(r'^(?:please )?(?:open|launch|start) (?:the )?(.+?)(?: app)?$').firstMatch(said);
  if (open != null) return line('neutral', '[[open app=${open.group(1)}]]\nOpening ${open.group(1)}.');

  final remIn = RegExp(r'remind me in (\d+) ?(min|mins|minute|minutes|hour|hours)s? (?:to )?(.+)').firstMatch(said);
  if (remIn != null) {
    return line('neutral', '[[remind at=in ${remIn.group(1)} ${remIn.group(2)} | ${remIn.group(3)}]]\nOkay, I\'ll remind you. ($offline, but alarms always work.)');
  }
  final remAt = RegExp(r'remind me (?:at|by) (\d{1,2}(?::\d{2})?\s?(?:am|pm)?)(?: (tomorrow|today))? (?:to )?(.+)').firstMatch(said);
  if (remAt != null) {
    return line('neutral', '[[remind at=${remAt.group(2) ?? 'today'} ${remAt.group(1)!.replaceAll(' ', '')} | ${remAt.group(3)}]]\nReminder set. Alarms work even offline!');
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
  if (RegExp(r'^(hi|hey|hello)\b').hasMatch(said)) return line('happy', 'Hi Hiro! $offline: alarms, your plan, opening apps, the time, and where you are.');
  return line('gentle',
      "$offline. I can open apps, set reminders, add to your plan, tell you the time and where you are. Everything else needs the internet, so try again when you're back online.");
}
