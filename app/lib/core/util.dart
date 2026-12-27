// Small helpers: dates/times, and turning text into something nice to say.
import 'dart:async';
import 'package:intl/intl.dart';

String _pad(int n) => n.toString().padLeft(2, '0');
String dayKey([DateTime? d]) {
  d ??= DateTime.now();
  return '${d.year}-${_pad(d.month)}-${_pad(d.day)}';
}

String timeKey([DateTime? d]) {
  d ??= DateTime.now();
  return '${_pad(d.hour)}:${_pad(d.minute)}';
}

const _weekdays = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];

/// "today", "tomorrow", "friday", "2026-12-01" → "YYYY-MM-DD"
String parseDay(String? v) {
  final s = (v ?? '').trim().toLowerCase();
  final now = DateTime.now();
  if (s.isEmpty || s == 'today') return dayKey(now);
  if (s == 'tomorrow') return dayKey(now.add(const Duration(days: 1)));
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return s;
  final wd = _weekdays.indexWhere((w) => s.startsWith(w.substring(0, 3)));
  if (wd >= 0) {
    var diff = (wd + 1 - now.weekday) % 7;
    if (diff == 0) diff = 7;
    return dayKey(now.add(Duration(days: diff)));
  }
  return dayKey(now);
}

/// "17:00", "5pm", "5:30 pm" → "17:00"; nothing usable → ""
String parseTime(String? v) {
  final m = RegExp(r'^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$').firstMatch((v ?? '').trim().toLowerCase());
  if (m == null) return '';
  var h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2) ?? '0');
  if (m.group(3) == 'pm' && h < 12) h += 12;
  if (m.group(3) == 'am' && h == 12) h = 0;
  if (h > 23 || min > 59) return '';
  return '${_pad(h)}:${_pad(min)}';
}

/// "2026-11-29 17:00", "today 5pm", "tomorrow 9:30", "in 10 minutes" → DateTime
DateTime? parseWhen(String? v) {
  final s = (v ?? '').trim().toLowerCase();
  final rel = RegExp(r'^in\s+(\d+)\s*(min|mins|minute|minutes|hour|hours|h|m)$').firstMatch(s);
  if (rel != null) {
    final n = int.parse(rel.group(1)!);
    return DateTime.now().add(rel.group(2)!.startsWith('h') ? Duration(hours: n) : Duration(minutes: n));
  }
  final parts = s.split(RegExp(r'\s+'));
  final rest = parts.skip(1).join(' ');
  final time = parseTime(rest).isNotEmpty ? parseTime(rest) : parseTime(parts.first);
  if (time.isEmpty) return null;
  final day = parseTime(parts.first).isNotEmpty ? dayKey() : parseDay(parts.first);
  return DateTime.tryParse('${day}T$time:00');
}

String niceWhen(DateTime d) {
  final today = dayKey();
  final tmr = dayKey(DateTime.now().add(const Duration(days: 1)));
  final day = dayKey(d) == today ? 'today' : dayKey(d) == tmr ? 'tomorrow' : DateFormat('EEE, MMM d').format(d);
  return '$day ${DateFormat('h:mm a').format(d)}';
}

/// Words free voices read badly (or spell out), and how to say them.
final _sayAs = <RegExp, String>{
  RegExp(r'\bh+m+p+h+\b', caseSensitive: false): 'humph',
  RegExp(r'\bh+m+f+\b', caseSensitive: false): 'humph',
  RegExp(r'\bh+m{2,}\b', caseSensitive: false): 'hmm',
  RegExp(r'\bt+s+k+\b|\btch\b', caseSensitive: false): 'tsk',
  RegExp(r'\b(?:ha){2,}h?\b', caseSensitive: false): 'haha',
  RegExp(r'\blol\b', caseSensitive: false): 'haha',
  RegExp(r'\bu+g+h+\b', caseSensitive: false): 'ugh',
  RegExp(r'\bHir0\b'): 'Hiro',
  RegExp(r'[~→←•]'): ' ',
};

// Actions she writes like *yawns* or (giggles): said as the sound, never as the word.
const _actionWords = r'yawn|stretch|laugh|giggl|chuckl|snicker|sigh|smil|grin|blush|pout|huff|hmph|humph|gasp|wink|nod|shrug|tilt|lean|look|glanc|cross|turn|hug|clap|hum|sniff|cough|groan|whisper|pat|wav|roll|teas|smirk|sneez|cheer|jump|bounc|puff|frown|sulk|mumbl|mutter|grumbl|scoff|snort|star|blink|beam|squeal|cri|cry|sob|tap|sip|munch|chew|eat|stomp|fold|pok|nudg|spin|twirl|hid|peek|rub|scratch|clear|bow|salut|yell|shout|sing|whistl|facepalm|eye|head|pause|thinks?|in a ';
final _action = RegExp(
    r'(?<!\*)\*(?!\*)\s*((?:' + _actionWords + r')[^*\n]{0,50}?)\s*\*(?!\*)|\(\s*((?:' + _actionWords + r')[^)\n]{0,50}?)\s*\)|\[(?!\[)\s*((?:' + _actionWords + r')[^\]\n]{0,50}?)\s*\](?!\])',
    caseSensitive: false);
final _sounds = <RegExp, String>{
  RegExp(r'yawn', caseSensitive: false): 'Hwaaah… ',
  RegExp(r'laugh|giggl|chuckl|snicker', caseSensitive: false): 'Hehe. ',
  RegExp(r'sigh', caseSensitive: false): 'Haah… ',
  RegExp(r'gasp', caseSensitive: false): 'Eh?! ',
  RegExp(r'huff|hmph|humph|pout|scoff|snort|cross|sulk|stomp|fold', caseSensitive: false): 'Humph. ',
  RegExp(r'sneez', caseSensitive: false): 'Achoo! ',
  RegExp(r'cough|clear', caseSensitive: false): 'Ahem. ',
  RegExp(r'groan|grumbl', caseSensitive: false): 'Ugh. ',
  RegExp(r'sniff|sob|cri|cry', caseSensitive: false): 'Sniff… ',
  RegExp(r'^hum', caseSensitive: false): 'Hmm hmm. ',
};

/// Turn written actions into the sound she makes (or nothing).
String actionsToSounds(String text) => text.replaceAllMapped(_action, (m) {
      final a = (m.group(1) ?? m.group(2) ?? m.group(3) ?? '').trim();
      for (final e in _sounds.entries) {
        if (e.key.hasMatch(a)) return e.value;
      }
      return ' ';
    });

/// Clean a reply for speaking and captions: no markdown, emoji or Dzongkha script
/// (no free voice can read it yet), and actions become sounds.
String speakable(String text) {
  var t = actionsToSounds(text)
      .replaceAll(RegExp(r'^\s*(?:[-•*]|\d+[.)])\s+', multiLine: true), '')
      .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
      .replaceAllMapped(RegExp(r'`([^`]*)`'), (m) => m.group(1)!)
      .replaceAll(RegExp(r'\*\*|__|\*|_|#+\s'), '')
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m.group(1)!)
      .replaceAll(RegExp(r'[ༀ-࿿]+'), ' ')
      .replaceAll(RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]', unicode: true), '');
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String pronounce(String text) {
  var t = text;
  _sayAs.forEach((re, say) => t = t.replaceAll(re, say));
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String calendarLink(String text, DateTime at, {int minutes = 30}) {
  String f(DateTime d) => '${d.year}${_pad(d.month)}${_pad(d.day)}T${_pad(d.hour)}${_pad(d.minute)}00';
  final end = at.add(Duration(minutes: minutes));
  return 'https://calendar.google.com/calendar/render?action=TEMPLATE&text=${Uri.encodeComponent(text)}'
      '&dates=${f(at)}/${f(end)}&details=${Uri.encodeComponent('Reminder from Yura 💜')}';
}

/// The phone's speech recognition often mishears her name ("Eura", "Euro",
/// "you're a"…). At the start of what Hiro said, it's always "Yura".
String fixName(String said) => said.replaceFirst(
    RegExp(r"^\s*(?:(hey|hi|ok|okay)\s+)?(?:eura|euro|eurah|yora|yura|yuura|ura|you ?ra|you'?re a|hiyura|aura|laura|nura)\b[,.!]?", caseSensitive: false),
    'Yura,').replaceAll(RegExp(r'^Yura,\s*'), 'Yura, ').trim();

/// Splits what she says into short pieces for her Real voice: the first piece
/// is one sentence (so she starts talking fast), the rest up to ~220 letters.
List<String> splitForSpeech(String text) {
  final sentences = RegExp(r'[^.!?…\n]+[.!?…]*\s*').allMatches(text).map((m) => m.group(0)!.trim()).where((s) => s.isNotEmpty).toList();
  if (sentences.isEmpty) return [text];
  final out = <String>[sentences.first];
  for (final s in sentences.skip(1)) {
    if (out.length > 1 && out.last.length + s.length < 220) {
      out[out.length - 1] = '${out.last} $s';
    } else {
      out.add(s);
    }
  }
  // A very short first piece ("Hi!") joins the next one, so the voice sounds natural.
  if (out.length > 1 && out.first.length < 12) {
    out[1] = '${out.first} ${out[1]}';
    out.removeAt(0);
  }
  return out;
}

/// Did Hiro call her name? (For "Hey Yura" with the phone's own speech
/// recognition, which often hears her name a little wrong.)
bool saysName(String heard) => RegExp(
        r"\b(yura|yuura|yoora|yourra|yora|eura|eurah|iura|yu ra)\b|\b(hey|hi|ok|okay|oi)\s+(ura|you ra)\b",
        caseSensitive: false)
    .hasMatch(heard);

final _nameRe = RegExp(
    r"\b(?:(?:hey|hi|ok|okay|oi)\s+)?(?:yura|yuura|yoora|yourra|yora|eura|eurah|iura|yu ra|ura|you ra|euro|laura|aura|nura|yuri|yeah ra)\b[,.!?]*\s*",
    caseSensitive: false);

/// What Hiro said before her name ("good morning yura" → "good morning"), without hey/hi.
String beforeName(String heard) {
  if (!saysName(heard)) return '';
  final m = _nameRe.firstMatch(heard);
  return m == null ? '' : heard.substring(0, m.start).replaceAll(RegExp(r'[,.!?\s]+$'), '').trim();
}

/// What Hiro said after her name ("hey yura hide" → "hide"). "" if nothing.
String afterName(String heard) {
  final m = RegExp(
          r"\b(?:(?:hey|hi|ok|okay|oi)\s+)?(?:yura|yuura|yoora|yourra|yora|eura|eurah|iura|yu ra|ura|you ra|euro|laura|aura|nura|yuri|yeah ra)\b[,.!?]*\s*",
          caseSensitive: false)
      .firstMatch(heard);
  return m == null ? '' : heard.substring(m.end).replaceAll(RegExp(r'[.!?]+$'), '').trim();
}


/// A spoken message, cleaned for the quick commands: lower case, her name and
/// "hey" taken off the front, and the dots and commas speech-to-text adds
/// ("Hey, Yura. Next song." → "next song").
/// "Turn off data and turn on wifi" style: Wi-Fi / mobile data on or off (the
/// first one asked; the brain handles two at once).
({String what, bool on})? netCommand(String t) {
  final x = t.toLowerCase().replaceAll('wi-fi', 'wifi').replaceAll('wi fi', 'wifi').replaceAll(RegExp(r"\bthe |\bmy |\bmobile |\bcellular |\binternet "), '');
  final m = RegExp(r'^(?:(?:turn|switch|put) )?(on|off|enable|disable|open|close|start|stop) (wifi|data)$').firstMatch(x) ??
      RegExp(r'^(?:turn|switch|put) (wifi|data) (on|off)$').firstMatch(x) ??
      RegExp(r'^(wifi|data) (on|off)$').firstMatch(x);
  if (m == null) return null;
  final a = m.group(1)!, b = m.group(2)!;
  final what = a == 'wifi' || a == 'data' ? a : b;
  final how = what == a ? b : a;
  return (what: what, on: const ['on', 'enable', 'open', 'start'].contains(how));
}

/// Small things anyone could undo at once (scroll a reel, pause, skip a song,
/// volume): when she isn't quite sure it was his voice (a loud reel playing),
/// she still does these. Never for someone who clearly isn't him.
bool harmlessCommand(String said) => RegExp(
      r'^(?:scroll(?: down| up)?|(?:go to (?:the )?)?next(?: one| reel| video| short| song)?|skip(?: it| this| song| this (?:one|reel|video|song))?|swipe(?: up| down)?|go back|back|'
      r'(?:(?:go )?(?:back )?to )?(?:the )?(?:previous|last)(?: one| reel| video| short| song)?|'
      r'like(?: it| this| that)?|like (?:this|the|that) (?:reel|video|post|one)|double tap|pause(?: it)?|play(?: it)?|resume|stop(?: scrolling)?|enough|that.?s enough|keep (?:on )?scrolling(?: every \d+ ?(?:s|sec|secs|seconds)?)?|'
      r'(?:turn (?:it|the volume) )?(?:volume )?(?:up|down|louder|quieter|softer)|make it (?:louder|quieter|softer)|mute|unmute)$',
    ).hasMatch(quickText(said));

String quickText(String text) {
  var t = text.toLowerCase().trim().replaceAll(RegExp(r'[“”"]'), '');
  t = t.replaceFirst(RegExp(r"^(?:(?:hey|hi|ok|okay|oi)[\s,.!]+)?(?:(?:yura|eura|ura)\b[\s,.!?]*)+"), ''); // "Yura, Yura, …" too
  t = t.replaceAll(RegExp(r'[.!?,]+\s*$'), '').replaceAll(RegExp(r'\s*[,.!?]+\s*'), ' ').trim();
  t = t.replaceFirst(RegExp(r'\s+(?:yura|eura)$'), ''); // "stop it, Yura"
  return t.replaceFirst(RegExp(r'\s+(?:please|thanks|thank you)$'), '').trim();
}

/// The command without polite wrappers: "can you please skip this song for me yura" → "skip this song".
String bareCommand(String t) {
  var x = t.toLowerCase().replaceAll(RegExp(r"[.!?,]+"), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  final front = RegExp(r"^(?:please|pls|can you|could you|will you|would you|can u|hey|ok|okay|yura|eura|just|now|quickly|yo|hmm|um|uh|so|and)\s+");
  final back = RegExp(r"\s+(?:please|pls|now|for me|yura|eura|thanks|thank you|quickly|right now|already|okay|ok)$");
  for (var i = 0; i < 6; i++) {
    final y = x.replaceFirst(front, '').replaceFirst(back, '').trim();
    if (y == x) break;
    x = y;
  }
  return x;
}

/// Music by voice, instantly: 'pause' | 'play' | 'next' | 'previous' | null.
String? musicCommand(String t) {
  final x = bareCommand(t);
  const it = r"(?: (?:the |this |that |my )?(?:music|song|songs|track|it|playing|one))?";
  if (RegExp("^(?:pause|stop|hold on|be quiet|quiet|shush|mute|turn off|switch off|stop playing)$it\$").hasMatch(x) ||
      RegExp(r"^(?:the )?(?:music|song) (?:off|stop|pause)$").hasMatch(x)) {
    return 'pause';
  }
  if (RegExp("^(?:resume|continue|unpause|play|keep playing|carry on|start)$it(?: again)?\$").hasMatch(x) ||
      RegExp(r"^(?:the )?music (?:on|back on)$").hasMatch(x)) {
    return 'play';
  }
  if (RegExp(r"^(?:next|skip|change|switch|another|a different|different)(?: (?:the |this |that |it|to the next |to another |one))?(?: ?(?:song|music|track|one))?$").hasMatch(x) ||
      RegExp(r"^(?:play |put on |give me |i want |i wanna |let'?s have |go to )?(?:another|a different|the next|next|some other|a new) (?:song|one|track|music)$").hasMatch(x) ||
      RegExp(r"^(?:skip|change|next) (?:it|this|that)(?: one| song)?$").hasMatch(x) ||
      RegExp(r"^(?:i )?(?:don'?t|do not) like (?:this|it|that)(?: song| one| music)?$").hasMatch(x) ||
      RegExp(r"^(?:this|that) (?:song|one) (?:is )?(?:boring|bad|sucks)$").hasMatch(x)) {
    return 'next';
  }
  if (RegExp(r"^(?:previous|go back|back|last|play the last|play the previous|go to the previous|go to the last|back to the last|go back to the last|go back to the previous|back one|go back one)(?: (?:one|song|track|music))?$").hasMatch(x)) return 'previous';
  return null;
}

/// Phone volume by voice, instantly: 'up' | 'down' | 'mute' | 'unmute' | 'max' | null.
String? volumeCommand(String t) {
  final x = bareCommand(t);
  if (RegExp(r"^(?:volume up|turn (?:it |the volume |the music )?up|louder|a bit louder|make it louder|increase (?:the )?volume|raise (?:the )?volume)$").hasMatch(x)) return 'up';
  if (RegExp(r"^(?:volume down|turn (?:it |the volume |the music )?down|quieter|softer|a bit quieter|lower|make it quieter|decrease (?:the )?volume|lower (?:the )?volume|too loud)$").hasMatch(x)) return 'down';
  if (RegExp(r"^(?:full volume|max volume|volume (?:max|full)|maximum volume|loudest)$").hasMatch(x)) return 'max';
  if (RegExp(r"^(?:mute(?: the phone| the volume)?|volume off)$").hasMatch(x)) return 'mute';
  if (RegExp(r"^(?:unmute(?: the phone| the volume)?|volume on|sound on)$").hasMatch(x)) return 'unmute';
  return null;
}

/// Flashlight by voice, instantly: true (on) | false (off) | null.
bool? torchCommand(String t) {
  final x = bareCommand(t);
  final m = RegExp(r"^(?:turn |switch |put )?(on|off) (?:the |my )?(?:torch|flashlight|flash light|light)$|^(?:turn |switch |put )?(?:the |my )?(?:torch|flashlight|flash light) (on|off)$").firstMatch(x);
  if (m != null) return (m.group(1) ?? m.group(2)) == 'on';
  if (RegExp(r"^(?:torch|flashlight|i need (?:a |the )?(?:torch|flashlight|light)|it'?s (?:too )?dark)$").hasMatch(x)) return true;
  return null;
}

/// Camera mode by voice: 'open', 'close', 'comments on', 'comments off' or null.
/// [cameraOn]: camera mode is open now ("look at this" then just shows her).
String? cameraCommand(String t, {required bool cameraOn}) {
  final off = RegExp(
      r"\b(stop|no more|don'?t|do not|enough|quit|cancel|pause|mute) (the )?(comment|commenting|comments|commentary|talking|describing|narrating|narration|reacting|telling me)\b|"
      r"\b(turn|switch|shut) (off|down) (the )?(comments?|commentary)\b|\b(comments?|commentary) off\b|"
      r"\b(be|stay|keep) quiet\b|\bquiet( please| now)?\b|\b(shh+|shush|hush|silence)\b|"
      r"\bi don'?t (need|want) (your )?(comments?|commentary)\b|\b(stop talking|zip it)\b|"
      // (How "comment" gets misheard with his accent.)
      r"\b(commons?|commend|kament|comet) off\b|^no comments?$");
  final on = RegExp(
      r"\b(start|keep|begin|continue|go on) (the )?(comment|commenting|comments|commentary|talking about|describing|narrating|reacting)\b|"
      r"\b(turn|switch|put) on (the )?(comments?|commentary)\b|\b(comments?|commentary) on\b|\bauto ?comments?\b|"
      r"\b(comment|react) on (things|stuff|everything|what you see|it all)\b|\bcomment (when|if) you\b|"
      r"\b(talk|chat|tell me) about (things|stuff|everything|what you see|what we see|it all)\b|"
      r"\btell me (what|whatever|anything|everything|if|when) (you see|you notice|you find|interesting|fun|cool)\b|"
      r"\b(describe|narrate|explain) (things|stuff|everything|what you see|the place|around)\b|"
      r"\bsay something (when|if|about)\b|\b(be my|like a) (tour )?guide\b|\bguide me\b|"
      r"\b(point out|look out for|keep an eye out|watch out for) (things|stuff|anything|cool|interesting)\b|\bkeep (an eye|watching|looking)\b|"
      r"\b(give me|do (a|the)) (commentary|running commentary)\b|"
      r"\b(commons?|commend|kament|comet) on\b|^(comments?|commenting|commentary|come on|common|commons)( mode)?( on)?$");
  // ("camra", "kamra", "camara": how speech-to-text often hears "camera".)
  final close = RegExp(
      r"\b(close|exit|leave|stop|turn off|turn of|switch off|shut|off|shut down|end) (the |your |this |my )?(?:camera|camra|kamra|camara|kamera|cam)( mode)?\b|"
      r"\b(turn|switch|shut) (the |your |this )?(?:camera|camra|kamra|camara|kamera|cam) (off|of|down)\b|\b(?:camera|camra|kamra|camara|kamera|cam) (off|close|closed)\b|"
      r"\bno more (?:camera|camra|kamra|camara|kamera|cam)\b|\bput the (?:camera|camra|kamra|camara|kamera|cam) away\b|\bgo back (home|inside)\b|"
      r"^(turn|switch|shut) (it|this) (off|of|down)( please)?$|^(close|exit) (it|this)( please)?$|^(off|close) (it|this)( please)?$");
  final open = RegExp(
      r"\b(open|start|turn on|switch on|use) (the |your |my )?(back )?camera\b|\bcamera (mode|on)\b|"
      r"\b(look|see) (with|through) (me|my (phone|camera|eyes))\b|\b(come|go) (out )?(with me|outside with me)\b|"
      r"\bsee (this|what i see|what i'?m seeing)\b|\b(look at|check out) (this|that|here)\b|\b(i want to|let me|can i) show you\b|\bshow you something\b");
  if (cameraOn) {
    if (close.hasMatch(t)) return 'close';
    if (off.hasMatch(t)) return 'comments off';
    if (on.hasMatch(t)) return 'comments on';
    return null;
  }
  // Only short asks open it, so "did you see this news about…" stays a chat.
  if (close.hasMatch(t) || t.split(' ').length > 8) return null;
  if (open.hasMatch(t)) return 'open';
  return null;
}

/// Her reply arrives word by word; this hands out whole sentences to say as
/// soon as they are complete, so she starts talking before the reply is done.
class SpeechChunker {
  String _queued = ''; // what was already handed out (as said aloud)
  bool _cut = false; // a long answer: the rest goes to the chat
  String? mood;
  static const _limit = 300;

  /// The words so far, without the hidden [[lines]] (or a half-written one).
  static String visible(String raw) {
    var t = raw.replaceAll(RegExp(r'\[\[[^\]]*\]\]'), ' ');
    final open = t.indexOf('[[');
    if (open >= 0) t = t.substring(0, open);
    if (t.endsWith('[')) t = t.substring(0, t.length - 1);
    final fences = '```'.allMatches(t).length;
    if (fences.isOdd) t = t.substring(0, t.lastIndexOf('```'));
    return t;
  }

  /// New complete sentences in [raw] (the reply so far).
  List<String> feed(String raw) {
    if (mood == null && raw.contains(']]')) {
      final m = RegExp(r'mood\s*=\s*(\w+)', caseSensitive: false).firstMatch(raw.substring(0, raw.indexOf(']]')));
      if (m != null) mood = m.group(1)!.toLowerCase();
    }
    if (_cut) return const [];
    final v = visible(raw);
    // A space (or a hidden line) after the last sentence means it really ended.
    final s = speakable(v) + (v.length > v.trimRight().length ? ' ' : '');
    if (!s.startsWith(_queued)) return const []; // a different answer (another model took over)
    final rest = s.substring(_queued.length);
    final ends = RegExp(r'[.!?…]+["”’)]*\s').allMatches(rest).toList();
    if (ends.isEmpty) return const [];
    final end = ends.last.end;
    final piece = rest.substring(0, end).trim();
    if (_queued.isEmpty && piece.length < 12) return const []; // "Hi!" waits for the next sentence
    _queued = s.substring(0, _queued.length + end);
    if (_queued.length > _limit) _cut = true;
    return [piece];
  }

  /// Whatever is left to say once the whole reply ([text], hidden lines removed) is in.
  List<String> finish(String text) {
    final s = speakable(text);
    if (_queued.isEmpty) {
      if (s.length <= 420) return s.isEmpty ? const [] : splitForSpeech(s);
      final first = RegExp(r'[^.!?]+[.!?]+').allMatches(s).take(2).map((m) => m.group(0)).join(' ');
      return splitForSpeech('${first.isEmpty ? s.substring(0, 300) : first} The rest is in the chat, Hiro.');
    }
    final said = _queued.trimRight();
    if (!s.startsWith(said)) return const [];
    final rest = s.substring(said.length).trim();
    if (rest.isEmpty) return const [];
    if (_cut || said.length + rest.length > 420) return const ['The rest is in the chat, Hiro.'];
    return splitForSpeech(rest);
  }
}

/// Pieces for her voice that can keep arriving while she is already talking.
class SpeechFeed {
  final parts = <String>[];
  bool done = false;
  Completer<void> _more = Completer<void>();

  SpeechFeed([Iterable<String> start = const [], this.done = false]) {
    parts.addAll(start);
  }

  String get text => parts.join(' ');
  Future<void> get more => _more.future;

  void add(Iterable<String> p) {
    if (p.isEmpty) return;
    parts.addAll(p);
    _poke();
  }

  void finish() {
    done = true;
    _poke();
  }

  void _poke() {
    final c = _more;
    _more = Completer<void>();
    c.complete();
  }
}


/// Her tiny first reaction, chosen from what Hiro actually said:
/// 'name' (just her name: "Hm?"), 'think' (a question: "Hmm…"), 'okay' (asks her
/// to do something: "Okay!"), 'soft' (he's tired/sad: "Aww…"), 'surprise' (news:
/// "Eh?!"), 'listen' (telling her something: "Mm-hm."), or null: no sound, because
/// her answer or the action itself comes at once (greetings, music, torch…).
String? reactionKind(String said) {
  final x = bareCommand(said);
  if (x.isEmpty) return null;
  if (RegExp(r"^(?:hey |hi |oi |ok |okay )?(?:yura|eura|ura|euro)$").hasMatch(x)) return 'name';
  // Done at once, or her answer is the reaction (a "Hm?" before "Hi!" sounds odd).
  if (musicCommand(x) != null || volumeCommand(x) != null || torchCommand(x) != null) return null;
  if (cameraCommand(x, cameraOn: true) != null || cameraCommand(x, cameraOn: false) != null) return null;
  if (RegExp(r"^(?:play|put on|open|launch|start|close|stop|pause|skip|next|scroll|like|hide|come back|camera|look at this)\b").hasMatch(x)) return null;
  if (RegExp(r"^(?:hi|hello|hey|hii+|yo|sup|what'?s up|good (?:morning|night|evening|afternoon)|kuzuzangpo|kuzu|bye|goodbye|good ?night|see you|thanks?|thank you|kadrinchey|ok|okay|yes|yeah|yep|no|nope|sure|fine|cool|nice|wow|haha|lol|hehe)\b").hasMatch(x) &&
      x.split(' ').length <= 4) {
    return null;
  }
  if (RegExp(r"\b(?:tired|exhausted|sad|sick|ill|hurt|hurts|pain|lonely|alone|stressed|stress|depressed|bad day|crying|cried|upset|angry|mad at|headache|fever|cold|miss (?:her|him|you|home|them)|failed|lost my|broke up|scared|worried|anxious|can'?t sleep|bored)\b").hasMatch(x)) {
    return 'soft';
  }
  if (RegExp(r"^(?:guess what|you know what|oh my god|omg|oh no|listen|yura listen)\b|\bi (?:got|won|passed|did it|finished|bought|made it|found)\b|\b(?:can'?t believe|no way)\b").hasMatch(x)) return 'surprise';
  if (said.trim().endsWith('?') ||
      RegExp(r"^(?:what|what'?s|whats|why|how|when|where|who|whose|which|can|could|do|does|did|is|are|was|were|will|would|should|shall|have|has|tell me|explain|any|do you know)\b").hasMatch(x)) {
    return 'think';
  }
  if (RegExp(r"^(?:set|remind|add|make|write|send|message|text|call|ring|find|search|look up|show|turn|give|help|check|book|save|note|remember|translate|cook|teach|read|count|plan|calculate|wake me|let'?s|i want|i need|i'?d like|can you|could you)\b").hasMatch(x)) {
    return 'okay';
  }
  return x.split(' ').length >= 4 ? 'listen' : null;
}

/// Switching and closing apps by voice. Returns (kind, app name):
/// switch (to a named app), last (the app before), close (a named app, or ''
/// for the one in front), closeAll, recents, home, back (the phone's back button).
({String kind, String name})? appCommand(String said) {
  final t = said.trim().toLowerCase().replaceAll(RegExp(r'[.!?,]+'), '').replaceAll(RegExp(r'^(?:please |can you |could you |yura )+'), '').replaceAll(RegExp(r' please$'), '').trim();
  const app = r"(?:the |my )?(.+?)(?: app| application)?";
  bool okName(String n) =>
      n.isNotEmpty && n.split(' ').length <= 3 && !n.endsWith(' mode') && !RegExp(r'^(it|this|that|camera|the camera|music|song|songs|the music|comments?|scrolling|talking|timer|alarm|light|torch|lights|door|window|bed|sleep|me|you|yourself|garden|cafe|café|coffee shop|kitchen|room|your room|park|outside|desk|your desk|bedroom|office|work|school|market|town|shop|the shop)$').hasMatch(n);
  if (RegExp(r'^(close|clear|kill|shut|stop|end) (all|every|everything|all of)( the| my| of my| of the)?( (apps|applications|background apps|recent apps|running apps|apps in the background))?$|^clear (recents|recent apps|the recent apps|background)$').hasMatch(t)) {
    return (kind: 'closeAll', name: '');
  }
  if (RegExp(r'^((show|open)( me)? (the |my )?)?(recent apps|recents|recent|running apps|app switcher|multitasking|all apps i opened)$').hasMatch(t)) return (kind: 'recents', name: '');
  if (RegExp(r'^(go )?(to )?(the )?home( screen| page)?$|^go home$').hasMatch(t)) return (kind: 'home', name: '');
  if (RegExp(r'^(press |hit )?(the )?back( button)?$|^go back$').hasMatch(t)) return (kind: 'back', name: '');
  if (RegExp(r'^(switch|swap|go|take me|jump|flip|hop) back( to (the )?(last|previous|other|old) (app|one))?$|^((go )?back to|open|switch to|swap to) (the )?(last|previous|other) (app|one)$|^(last|previous) app$|^switch apps?$').hasMatch(t)) {
    return (kind: 'last', name: '');
  }
  if (RegExp(r'^(close|exit|quit) (it|this|this app|the app)$').hasMatch(t)) return (kind: 'close', name: '');
  final close = RegExp('^(?:close|exit|quit|kill|shut(?: down)?|turn off) $app\$').firstMatch(t);
  if (close != null && okName(close.group(1)!)) return (kind: 'close', name: close.group(1)!);
  final sw = RegExp('^(?:(?:switch|swap|change|go|jump|move|flip|hop)(?: over)? (?:to|into)|take me to|(?:go )?back to|bring up|open|launch|start) (?:up )?$app\$').firstMatch(t);
  if (sw != null && okName(sw.group(1)!)) return (kind: 'switch', name: sw.group(1)!);
  return null;
}

/// What people call apps → the app's real name ("insta" → instagram).
String appNickname(String name) {
  final n = name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  const nick = {
    'insta': 'instagram', 'ig': 'instagram', 'gram': 'instagram',
    'fb': 'facebook', 'face book': 'facebook',
    'yt': 'youtube', 'you tube': 'youtube', 'yt music': 'youtube music', 'ytm': 'youtube music',
    'wa': 'whatsapp', 'whats app': 'whatsapp', 'watsapp': 'whatsapp', 'watts up': 'whatsapp', 'whatsup': 'whatsapp',
    'tg': 'telegram', 'tele': 'telegram',
    'tik tok': 'tiktok', 'tick tock': 'tiktok', 'tiktok lite': 'tiktok lite',
    'snap': 'snapchat', 'snap chat': 'snapchat',
    'x': 'x', 'twitter': 'x',
    'mail': 'gmail', 'email': 'gmail', 'g mail': 'gmail',
    'map': 'maps', 'google map': 'maps', 'google maps': 'maps',
    'browser': 'chrome', 'google chrome': 'chrome',
    'play store': 'play store', 'playstore': 'play store', 'store': 'play store',
    'camera app': 'camera', 'gallery': 'gallery', 'photos': 'photos', 'settings app': 'settings',
    'calculator': 'calculator', 'calc': 'calculator', 'clock': 'clock', 'alarm clock': 'clock',
    'netflix': 'netflix', 'spotify': 'spotify', 'messenger': 'messenger', 'fb messenger': 'messenger',
    'chatgpt': 'chatgpt', 'chat gpt': 'chatgpt', 'gemini': 'gemini', 'wechat': 'wechat', 'we chat': 'wechat',
    'linkedin': 'linkedin', 'linked in': 'linkedin', 'pinterest': 'pinterest', 'discord': 'discord', 'reddit': 'reddit',
    'capcut': 'capcut', 'cap cut': 'capcut', 'canva': 'canva', 'threads': 'threads',
  };
  return nick[n] ?? n;
}

/// "Open Insta and open Reels", "open Instagram and go to reels", "open reels
/// on Insta", "open Insta reels": an app, then a button in it. Several
/// readings, best first (which app is real is checked on the phone).
List<({String app, String button})> appThenButton(String said) {
  final t = said.trim().toLowerCase().replaceAll(RegExp(r'[.!?,]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  final out = <({String app, String button})>[];
  String clean(String x) => x.replaceFirst(RegExp(r'^(?:the|my)\s+'), '').replaceFirst(RegExp(r'\s+(?:app|application|button|tab|section|page)$'), '').trim();
  void add(String a, String b) {
    a = clean(a);
    b = clean(b);
    if (a.isNotEmpty && b.isNotEmpty && a.split(' ').length <= 3 && b.split(' ').length <= 4) out.add((app: a, button: b));
  }
  final open = r'(?:open|launch|start|go to|take me to|switch to)';
  // "…and search lofi", "…and message Karma": a bigger task, for her brain.
  const task = r'(?:search|find|play|type|write|send|message|text|call|reply|like|follow|post|share|watch|look|scroll|upload|delete|comment)\b';
  final m1 = RegExp('^$open (.+?) (?:and then|then|and|&) (?:(?:open|go to|tap(?: on)?|press|click(?: on)?|show(?: me)?|take me to|go into|into) )?(?!$task)(.+)\$').firstMatch(t);
  if (m1 != null) add(m1[1]!, m1[2]!);
  final joined = RegExp(r' (?:and|then|&) ').hasMatch(t);
  final m2 = joined ? null : RegExp('^(?:open|show me|go to|take me to) (.+?) (?:on|in) (.+)\$').firstMatch(t);
  if (m2 != null) add(m2[2]!, m2[1]!);
  if (!joined && m2 == null) {
    final m3 = RegExp(r'^(?:open|show me|go to) (\S+) (.+)$').firstMatch(t); // "open insta reels"
    if (m3 != null) add(m3[1]!, m3[2]!);
    final m4 = RegExp(r'^(?:open|show me|go to) (\S+ \S+) (.+)$').firstMatch(t); // "open youtube music library"
    if (m4 != null) add(m4[1]!, m4[2]!);
  }
  return out;
}

/// Her own screens by voice: 'chat', 'today', 'settings', 'close' or null.
String? screenCommand(String t) {
  if (RegExp(r'^(open|show)( me)? (the |our |my )?(chat|chats|conversation|chat history)$').hasMatch(t)) return 'chat';
  if (RegExp(r"^(open|show)( me)? (the |my )?(today|today page|today'?s (page|plan|tasks)|tasks|task list|to ?do( list)?|plan for today)$").hasMatch(t)) return 'today';
  if (RegExp(r'^(open|show)( me)? (the |your |my )?(settings|setting|settings page)$').hasMatch(t)) return 'settings';
  if (RegExp(r"^(close|hide|exit) (the |your |my )?(chat|chats|today|today page|tasks|settings|setting|settings page)$|^close (this|that) page$").hasMatch(t)) return 'close';
  return null;
}

/// "Yura, stop" / "Yura, wait" / "shut up Yura" while she talks.
bool stopCall(String said) {
  final t = said.toLowerCase();
  return saysName(t) && RegExp(r"\b(stop|wait|hold on|enough|quiet|shut up|shh+|pause|listen|hang on)\b").hasMatch(t);
}
