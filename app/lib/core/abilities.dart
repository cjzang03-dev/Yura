// Everything Yura can DO. Each ability's `line` is taught to her brain
// automatically, and `run` carries it out when her reply contains that line.
// To give Yura a new ability, add an entry here.
import 'dart:async';
import 'launcher.dart';
import 'life.dart';
import 'real_voice.dart';
import 'device.dart';
import 'tracker.dart';
import 'extras.dart';
import 'settings.dart';
import 'song_player.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'util.dart';
import 'world.dart';
import 'youtube.dart';

/// A note shown in the chat after an action, with an optional button.
class Note {
  final String text;
  final String? url, buttonLabel;
  final bool soft; // a secondary button (e.g. add to calendar)
  Note(this.text, {this.url, this.buttonLabel, this.soft = false});
}

/// What abilities can reach.
abstract class AbilityContext {
  Settings get settings;
  Life get life;
  Launcher get launcher;
  Future<void> saveSettings();
  Future<void> refreshWeather();
  void nextVoice();
  void onLifeChanged();
  Future<void> scheduleReminder(Reminder r);
  Future<void> cancelReminder(Reminder r);
  Extras get extras;
  Device get phone;
  ({double? lat, double? lon}) get position;
  /// Tiny Yura swipes the reel: next, back, like, pause, auto <seconds>, stop.
  Future<String> reel(String cmd);
  /// A real song (music + singing): the request goes to the free Gemini app.
  Future<String> makeSong(String request);
  /// Wi-Fi or mobile data on/off ([what]: wifi | data).
  Future<String> network(String what, bool on);
  /// What big Yura is busy with (cooking, news…), for her picture.
  void setActivity(String kind, {int step = 0, Duration length = const Duration(minutes: 20)});
  /// A message for someone, written and waiting for Hiro's "yes" (never sent before that).
  Future<String> draftMessage(String app, String who, String text);
  /// Writes words into the chat he has open (sent only after his "yes").
  Future<String> typeInChat(String text);
  /// "Call Mom": asks first; rings only after his "yes".
  Future<String> draftCall(String who, String number);
  /// Camera mode: open, close, comments on, comments off.
  Future<String> cameraDo(String what);
  /// Apps: back (to the last app), home, recents, `close NAME`, close this, close all.
  Future<String> appDo(String what);
  /// Press a button / scroll / type on the screen he's looking at.
  Future<String> screenDo(String what);
  /// A whole task in his apps, step by step (she reads the screen each time).
  Future<String> screenTask(String goal);
  /// Which of these song names is the one he asked for (any language or
  /// spelling: "phool" = "फूल")? Its index, or null.
  Future<int?> pickSong(String asked, List<String> names);
}

class Ability {
  final String id, line, about;
  final bool raw; // keep the value's letter case
  final FutureOr<Note?> Function(String value, AbilityContext ctx) run;
  const Ability(this.id, this.line, this.about, this.run, {this.raw = false});
}

const glowNames = ['purple', 'pink', 'red', 'blue', 'cyan', 'green', 'gold', 'white'];
const _roastNames = {'mild': 'mild 🌶️', 'medium': 'medium 🌶️🌶️', 'nomercy': 'no mercy 🌶️🌶️🌶️'};
double _clamp(double v, double a, double b) => (v.clamp(a, b) * 100).round() / 100;
bool _on(String v) => RegExp(r'^(on|yes|true)$', caseSensitive: false).hasMatch(v);
/// "some music", "anything", "my songs" → any song (shuffled).
bool anySong(String q) => RegExp(r'^(?:play )?(?:some|any|my|a|random)?\s*(?:music|songs?|tracks?|something|anything)?(?: please)?$', caseSensitive: false).hasMatch(q.trim());

/// "play coldplay", "can you play some lofi for me" → "coldplay", "some lofi".
/// "play music", "play me a song" → "music" (any song). Not games, videos or
/// "play with me". Works on a longer message too ("Play me a song. Hey Yura,
/// play me a music. Thank you.").
String? playRequest(String t) {
  final parts = t
      .toLowerCase()
      .split(RegExp(r'[.!?;]+|\b(?:hey|hi|ok|okay)\s+(?:yura|eura|ura)\b[,]?|^\s*(?:yura|eura)\b[,]?|\bthank(?:s| you)\b'))
      .map((x) => x.trim().replaceAll(RegExp(r'^(?:yura|eura|ura)\b[, ]*'), '').trim())
      .where((x) => x.isNotEmpty)
      // "play me a song play me a music": a request said twice in one breath.
      .expand((x) => _playOne(x) != null ? x.split(RegExp(r'\s+(?=play\s)')) : [x]);
  for (final part in parts.toList().reversed) {
    final q = _playOne(part);
    if (q != null) return q;
  }
  return null;
}

String? _playOne(String t) {
  final m = RegExp(r"^(?:please |can you |could you |will you |would you |let'?s )?(?:play|put on)\s+(.+?)(?:\s+(?:for me|please|now|for us))*$", caseSensitive: false).firstMatch(t.trim());
  if (m == null) return null;
  var q = m.group(1)!.trim().replaceFirst(RegExp(r'^(?:me|us)\s+'), '').trim();
  if (RegExp(r'^(it|that|this|again|the (?:song|music|track))$|\b(game|games|with me|together|video|videos|reels?|movie|episode|anime|rock paper|quiz|truth or dare|tag|chess|ludo|cards?)\b', caseSensitive: false).hasMatch(q)) return null;
  // "a music", "a song", "any song", "some songs" → any song.
  if (RegExp(r'^(?:a|an|any|some|my|random|nice|good)?\s*(?:music|songs?|tracks?|something|anything)$').hasMatch(q)) return 'music';
  // "the song Phool", "the music called Phool" → "Phool".
  final named = q.replaceFirst(RegExp(r'^(?:the |a )?(?:song|music|track)\s+(?:called |named |titled )?'), '').trim();
  return named.isEmpty ? q : named;
}

/// Plays the song (or singer) he named from the songs saved on his phone,
/// inside Yura, then keeps going with his other songs. "music" = all of them,
/// shuffled. Returns the first song's name, or null if it isn't on his phone.
Future<String?> playFromPhone(Device phone, String q, {bool ask = false, Future<int?> Function(String asked, List<String> names)? pick}) async {
  if (!await phone.songsAllowed(ask: ask)) return null;
  final all = await phone.findSongs('');
  if (all.isEmpty) return null;
  var picked = anySong(q) ? all : matchSongs(all, q);
  // Not found by spelling: her brain looks through his songs (any language,
  // any script: "phool" = "फूल", "gangnam" = "강남스타일").
  if (picked.isEmpty && !anySong(q) && pick != null) {
    final list = all.take(400).toList();
    final i = await pick(q, [for (final s in list) songName(s)]);
    if (i != null && i >= 0 && i < list.length) picked = [list[i]];
  }
  if (picked.isEmpty) return null;
  // Same-name songs by other singers come right after, so "next" plays them.
  final twins = anySong(q) ? <Song>[] : sameName(picked);
  final order = [picked.first, ...twins, ...picked.skip(1).where((x) => !twins.contains(x))];
  final ok = anySong(q) ? await songPlayer.play(all) : await songPlayer.play(order, shuffle: false, then: all);
  if (ok) {
    final also = twins.isEmpty ? '' : ' (also one by ${twins.map(singerOf).join(' and by ')}: say "next" for it)';
    return '${songName(songPlayer.current!)}$also';
  }
  // Couldn't open the files here: the phone's own music player plays it.
  final s = picked.first;
  if (!await phone.playSong(s.id)) return null;
  return songName(s);
}

/// Pause / play / next / previous: Yura's own music if it's on, else any app.
Future<void> musicKey(Device phone, String kind) async {
  if (songPlayer.active) {
    await switch (kind) { 'pause' => songPlayer.pause(), 'play' => songPlayer.resume(), 'next' => songPlayer.next(), _ => songPlayer.previous() };
  } else {
    await phone.mediaKey(kind);
  }
}

List<String> _split(String v) => v.split('|').map((s) => s.trim()).toList();

const _openers = {
  'app': 'open an app by name',
  'url': 'a web address starting with https://',
  'youtube': 'search or play something on YouTube',
  'search': 'a Google search',
  'maps': 'find a place on Google Maps',
  'spotify': 'search a song/artist on Spotify',
  'whatsapp': '<contact name or number> | <message>: opens WhatsApp with the message written; Hiro taps Send',
  'sms': '<contact name or number> | <message>: opens SMS with the message written; Hiro taps Send',
  'call': '<contact name or number>: asks "Call X?" and rings when he says yes',
  'email': '<contact name or email> | <subject> | <body>: opens email written; Hiro taps Send',
};

final List<Ability> abilities = [
  for (final e in _openers.entries)
    Ability('open ${e.key}', '[[open ${e.key}=${e.key == 'app' ? '<name>' : e.key == 'url' ? '<https://…>' : '…'}]]', e.value, (v, ctx) async {
      if (e.key == 'app') {
        final r = await ctx.launcher.openApp(v);
        if (r.error != null) return Note('⚠️ ${r.error}');
        return Note(r.url == null ? '📲 ${r.label}' : '', url: r.url, buttonLabel: r.label);
      }
      final r = ctx.launcher.build(e.key, v, ctx.settings.contacts);
      if (r.error != null) return Note('⚠️ ${r.error}');
      if (e.key == 'call' && r.url != null) {
        // Hands-free: she asks first and rings on his "yes".
        final who = r.label.replaceFirst('📞 Call ', '');
        return Note(await ctx.draftCall(who, r.url!.replaceFirst('tel:', '')), soft: true);
      }
      if (r.needsContact != null) {
        return Note("💬 WhatsApp is ready, but I don't have ${r.needsContact}'s number, so pick the chat yourself (or tell me the number to save it).",
            url: r.url, buttonLabel: r.label);
      }
      return Note('', url: r.url, buttonLabel: r.label);
    }, raw: true),
  Ability('message send', '[[message send=<app: whatsapp|messenger|instagram|telegram|sms|any> | <person> | <ONLY the words that person will read>]]',
      'write a message to someone; it goes only after Hiro says yes', (v, ctx) async {
    final p = _split(v);
    if (p.length < 3 || p[1].isEmpty) return null;
    return Note(await ctx.draftMessage(p[0], p[1], p.skip(2).join(' | ')), soft: true);
  }, raw: true),
  Ability('message type', '[[message type=<ONLY the words to write>]]', 'type into the chat he has open (sent only after he says yes)', (v, ctx) async {
    if (v.trim().isEmpty) return null;
    return Note(await ctx.typeInChat(v), soft: true);
  }, raw: true),
  Ability('app do', '[[app do=<back|home|recents|close <app name>|close this|close all>]]',
      'switch back to his last app, go to the home screen, show recent apps, or close an app / all background apps when he asks', (v, ctx) async {
    final w = v.trim().toLowerCase();
    if (w.isEmpty) return null;
    final msg = await ctx.appDo(w);
    return msg.isEmpty ? null : Note(msg, soft: true);
  }),
  Ability('screen do', '[[screen do=tap <the button\'s words>|scroll down|scroll up|type <words>]]',
      'press any button in the app on screen ("Reels", "Search", "Like", "Follow"…), scroll, or type into its box. After app open, put screen do on the next line to press something inside that app', (v, ctx) async {
    final w = v.trim();
    if (w.isEmpty) return null;
    final msg = await ctx.screenDo(w);
    return msg.isEmpty ? null : Note(msg, soft: true);
  }),
  Ability('screen task', '[[screen task=<the whole task, in full, as Hiro wants it done>]]',
      'a task in his apps that needs several steps or you don\'t know the buttons ("find Karma\'s last post and like it", "search anime on YouTube and play the first one", "reply to this post saying nice"): you do it step by step, reading the screen each time', (v, ctx) async {
    final w = v.trim();
    if (w.isEmpty) return null;
    final msg = await ctx.screenTask(w);
    return msg.isEmpty ? null : Note(msg, soft: true);
  }),
  Ability('camera do', '[[camera do=<open|close|comments on|comments off>]]',
      'camera mode: open it to look through his camera together, close it when he asks to turn it off / stop / exit, or turn your own comments on or off', (v, ctx) async {
    final w = v.trim().toLowerCase();
    if (!const ['open', 'close', 'comments on', 'comments off'].contains(w)) return null;
    await ctx.cameraDo(w);
    return null;
  }),
  Ability('contact add', '[[contact add=<name> | <phone with country code> | <email, optional>]]', 'save a contact Hiro gives you', (v, ctx) async {
    final p = _split(v);
    if (p.isEmpty || p[0].isEmpty || (p.length < 2)) return null;
    final name = p[0], phone = p.length > 1 ? p[1] : '', email = p.length > 2 ? p[2] : '';
    final old = ctx.settings.contacts.where((c) => c.name.toLowerCase() == name.toLowerCase()).firstOrNull;
    if (old != null) {
      if (phone.isNotEmpty) old.phone = phone;
      if (email.isNotEmpty) old.email = email;
    } else if (ctx.settings.contacts.length < 200) {
      ctx.settings.contacts.add(Contact(name: name, phone: phone, email: email));
    }
    return Note('📇 Saved contact: $name${phone.isNotEmpty ? ' ($phone)' : ''}');
  }, raw: true),
  Ability('contact remove', '[[contact remove=<name>]]', 'delete a contact', (v, ctx) {
    final c = findContact(ctx.settings.contacts, v);
    if (c == null) return null;
    ctx.settings.contacts.remove(c);
    return Note('🗑️ Contact removed: ${c.name}');
  }, raw: true),
  Ability('memory add', '[[memory add=<a lasting fact about Hiro, short>]]', 'remember something about Hiro', (v, ctx) async {
    final m = await ctx.life.addMemory(v);
    ctx.onLifeChanged();
    if (m == null && ctx.life.memoryFull) {
      return Note("🧠 My memory is full (${Life.memoryLimit} things). Open Settings → What Yura remembers and remove old ones, or tell me what to forget.");
    }
    return m == null ? null : Note('🧠 Remembered: ${m.text}');
  }, raw: true),
  Ability('memory forget', '[[memory forget=<memory number>]]', 'forget one memory', (v, ctx) async {
    final m = await ctx.life.forgetMemory(int.tryParse(v) ?? 0);
    ctx.onLifeChanged();
    return m == null ? null : Note('🧹 Forgot: ${m.text}');
  }),
  Ability('task add', '[[task add=<task> | <today|tomorrow|YYYY-MM-DD> | <HH:MM, optional>]]', "add to Hiro's plan", (v, ctx) async {
    final p = _split(v);
    final t = await ctx.life.addTask(p[0], date: p.length > 1 ? p[1] : null, time: p.length > 2 ? p[2] : null);
    ctx.onLifeChanged();
    if (t == null) return null;
    return Note('📅 Added: ${t.text}${t.date != dayKey() ? ' (${t.date})' : ''}${t.time.isNotEmpty ? ' at ${t.time}' : ''}');
  }, raw: true),
  Ability('task done', '[[task done=<task number>]]', 'tick off a task', (v, ctx) async {
    final t = await ctx.life.setDone(int.tryParse(v) ?? 0);
    ctx.onLifeChanged();
    return t == null ? null : Note('✅ Done: ${t.text}');
  }),
  Ability('task remove', '[[task remove=<task number>]]', 'delete a task', (v, ctx) async {
    final t = await ctx.life.removeTask(int.tryParse(v) ?? 0);
    ctx.onLifeChanged();
    return t == null ? null : Note('🗑️ Removed task: ${t.text}');
  }),
  Ability('remind at', "[[remind at=<YYYY-MM-DD HH:MM, or 'in 20 minutes'> | <what to remind>]]", 'set a reminder', (v, ctx) async {
    final p = _split(v);
    final at = parseWhen(p[0]);
    if (at == null) return Note('⚠️ I couldn\'t understand the time "${p[0]}"');
    final r = await ctx.life.addReminder(at, p.skip(1).join(' | '));
    if (r == null) return null;
    await ctx.scheduleReminder(r);
    ctx.onLifeChanged();
    return Note('⏰ Reminder ${niceWhen(r.at)}: ${r.text}', url: calendarLink(r.text, r.at), buttonLabel: '📅 Also add to Google Calendar', soft: true);
  }, raw: true),
  Ability('remind remove', '[[remind remove=<reminder number>]]', 'cancel a reminder', (v, ctx) async {
    final r = await ctx.life.removeReminder(int.tryParse(v) ?? 0);
    if (r != null) await ctx.cancelReminder(r);
    ctx.onLifeChanged();
    return r == null ? null : Note('🗑️ Reminder cancelled: ${r.text}');
  }),
  Ability('set speed', '[[set speed=faster|slower|normal]]', 'voice speed', (v, ctx) {
    final s = ctx.settings;
    s.rate = v == 'normal' ? 1.0 : _clamp(s.rate + (v == 'faster' ? 0.1 : -0.1), 0.7, 1.3);
    return Note('⚙️ Voice speed → ${s.rate}');
  }),
  Ability('set pitch', '[[set pitch=higher|lower|normal]]', 'voice pitch', (v, ctx) {
    final s = ctx.settings;
    s.pitch = v == 'normal' ? 1.1 : _clamp(s.pitch + (v == 'higher' ? 0.1 : -0.1), 0.7, 1.5);
    return Note('⚙️ Voice pitch → ${s.pitch}');
  }),
  Ability('set voice', '[[set voice=next]]', 'try another voice', (v, ctx) {
    final s = ctx.settings;
    if (s.realVoice) {
      final names = realVoices.keys.toList();
      s.realVoiceName = names[(names.indexOf(s.realVoiceName) + 1) % names.length];
      return Note('⚙️ Real voice → ${realVoices[s.realVoiceName]}');
    }
    ctx.nextVoice();
    return Note('⚙️ Voice → ${s.voice.isEmpty ? 'default' : s.voice}');
  }),
  Ability('set realvoice', '[[set realvoice=on|off]]', 'your natural Real voice, or the phone voice', (v, ctx) {
    ctx.settings.realVoice = _on(v);
    return Note('⚙️ Real voice ${ctx.settings.realVoice ? 'on' : 'off (phone voice)'}');
  }),
  Ability('set outfit', '[[set outfit=kira|usual|auto]]', 'what you wear: your kira, your usual clothes, or auto (kira on special days)', (v, ctx) {
    if (!['kira', 'usual', 'auto'].contains(v)) return null;
    ctx.settings.outfit = v;
    return Note('👘 Outfit → ${v == 'auto' ? 'kira on special days' : v}');
  }),
  Ability('set words', '[[set words=on|off]]', 'show your words on the screen over you (off: they stay in the Chat)', (v, ctx) {
    ctx.settings.wordsOnScreen = _on(v);
    return Note('⚙️ Words on screen ${ctx.settings.wordsOnScreen ? 'on' : 'off (in the Chat)'}');
  }),
  Ability('set brief', '[[set brief=on|off]]', 'the morning brief at 7 am (weather and news)', (v, ctx) {
    ctx.settings.morningBrief = _on(v);
    return Note('☀️ Morning brief ${ctx.settings.morningBrief ? 'on' : 'off'}');
  }),
  Ability('set wrapup', '[[set wrapup=on|off]]', 'the 9:30 pm night wrap-up', (v, ctx) {
    ctx.settings.nightWrap = _on(v);
    return Note('🌙 Night wrap-up ${ctx.settings.nightWrap ? 'on' : 'off'}');
  }),
  Ability('set heyyura', '[[set heyyura=on|off]]', 'listening for "Hey Yura" (the phone\'s own speech recognition)', (v, ctx) {
    ctx.settings.wakeWord = _on(v);
    return Note('🎙️ "Hey Yura" ${ctx.settings.wakeWord ? 'on' : 'off'}');
  }),
  Ability('set lockyura', '[[set lockyura=on|off]]', 'answering over the lock screen when he says "Hey Yura" with the phone locked', (v, ctx) {
    ctx.settings.lockYura = _on(v);
    return Note('🔒 Lock-screen Yura ${ctx.settings.lockYura ? 'on' : 'off'}');
  }),
  Ability('set tellmessages', '[[set tellmessages=on|off]]', 'saying who messaged him (only the name, never the message)', (v, ctx) {
    ctx.settings.tellMessages = _on(v);
    return Note('💬 Tell who messaged ${ctx.settings.tellMessages ? 'on' : 'off'}');
  }),
  Ability('set location', '[[set location=on|off]]', 'following his location (for weather, "near me" and places)', (v, ctx) async {
    ctx.settings.followLocation = _on(v);
    await ctx.refreshWeather();
    return Note('📍 Follow my location ${ctx.settings.followLocation ? 'on' : 'off'}');
  }),
  Ability('set myvoice', '[[set myvoice=on]]', 'answering only his voice (others are ignored; needs Settings → Learn my voice once). It can be turned OFF only in Settings, with his PIN', (v, ctx) {
    // Never off by voice or typing: someone else could ask for that.
    if (!_on(v)) return Note('🔒 "Only my voice" can only be turned off in Settings (with your PIN).');
    ctx.settings.onlyMyVoice = true;
    return Note('🎙️ Only your voice: on (if I haven\'t learned it yet: Settings → Learn my voice)');
  }),
  Ability('set tiny', '[[set tiny=on|off]]', 'tiny Yura over other apps', (v, ctx) {
    ctx.settings.miniYura = _on(v);
    return Note('🧸 Tiny Yura ${ctx.settings.miniYura ? 'on' : 'off'}');
  }),
  Ability('set handsfree', '[[set handsfree=on|off]]', 'keep listening after you answer', (v, ctx) {
    ctx.settings.handsFree = _on(v);
    return Note('⚙️ Hands-free ${ctx.settings.handsFree ? 'on' : 'off'}');
  }),
  Ability('set scroll', '[[set scroll=<seconds per reel, 5-120>]]', 'how fast "keep scrolling" goes', (v, ctx) {
    final n = int.tryParse(v.replaceAll(RegExp(r'[^0-9]'), ''));
    if (n == null) return null;
    ctx.settings.scrollEvery = n.clamp(5, 120);
    return Note('📱 Keep scrolling: every ${ctx.settings.scrollEvery} s');
  }),
  // ---- reels (tiny Yura swipes for Hiro) ----
  Ability('reel do', '[[reel do=next|back|like|pause|auto|auto <seconds>|stop]]', 'tiny Yura scrolls reels/shorts/videos for Hiro (only in video apps)', (v, ctx) async {
    final r = await ctx.reel(v);
    return r.isEmpty ? null : Note(r);
  }),
  // ---- songs: the free Gemini app makes them (music + singing, 30 s) ----
  Ability('song make', '[[song make=<the full song request>]]', 'a real song with music and singing, made in the free Gemini app', (v, ctx) async {
    final r = await ctx.makeSong(v);
    return r.isEmpty ? null : Note(r);
  }),
  // ---- cooking helper (her picture follows the cooking) ----
  Ability('cook step', '[[cook step=<step number>/<total steps> | <dish>]]', 'while guiding Hiro through a recipe, on every step', (v, ctx) {
    final m = RegExp(r'(\d+)').firstMatch(v);
    ctx.setActivity('cooking', step: int.tryParse(m?.group(1) ?? '') ?? 1, length: const Duration(minutes: 40));
    return null;
  }, raw: true),
  Ability('cook done', '[[cook done=yes]]', 'the dish is finished (serving)', (v, ctx) {
    ctx.setActivity('serve', length: const Duration(minutes: 3));
    return null;
  }),
  Ability('set voiceout', '[[set voiceout=on|off]]', 'speak out loud, or text only', (v, ctx) {
    ctx.settings.voiceout = _on(v);
    return Note('⚙️ Speaking out loud ${ctx.settings.voiceout ? 'on' : 'off'}');
  }),
  Ability('set roast', '[[set roast=mild|medium|nomercy]]', 'roast level', (v, ctx) {
    if (!_roastNames.containsKey(v)) return null;
    ctx.settings.roast = v;
    return Note('⚙️ Roast level → ${_roastNames[v]}');
  }),
  Ability('set free', '[[set free=on|off]]', 'free talk: blunt, real opinions, no lectures ("talk freely" / "be polite again")', (v, ctx) {
    ctx.settings.freeTalk = _on(v);
    return Note('⚙️ Free talk ${ctx.settings.freeTalk ? 'on' : 'off'}');
  }),
  Ability('set swear', '[[set swear=on|off]]', 'casual swearing ("you can swear" / "stop swearing")', (v, ctx) {
    ctx.settings.swearing = _on(v);
    return Note('⚙️ Swearing ${ctx.settings.swearing ? 'on' : 'off'}');
  }),
  Ability('set effects', '[[set effects=on|light|off]]', 'weather effects', (v, ctx) {
    if (!['on', 'light', 'off'].contains(v)) return null;
    ctx.settings.fx = v;
    return Note('⚙️ Weather effects → $v');
  }),
  Ability('set city', '[[set city=<city name>]]', 'the city for weather', (v, ctx) async {
    try {
      final loc = await Weather.findCity(v);
      if (loc == null) return Note('⚙️ Couldn\'t find "$v"');
      ctx.settings
        ..city = loc.city
        ..lat = loc.lat
        ..lon = loc.lon;
      await ctx.saveSettings();
      await ctx.refreshWeather();
      return Note('⚙️ Weather city → ${loc.city}');
    } catch (_) {
      return Note('⚙️ Couldn\'t find "$v"');
    }
  }, raw: true),
  Ability('rule add', '[[rule add=<the rule, short, written as an instruction to you>]]', "remember one of Hiro's personal rules", (v, ctx) {
    if (v.length > 200 || ctx.settings.rules.length >= 30) return null;
    ctx.settings.rules.add(v);
    return Note('📝 New rule: $v');
  }, raw: true),
  Ability('rule remove', '[[rule remove=<rule number>]]', 'forget one of his rules', (v, ctx) {
    final n = (int.tryParse(v) ?? 0) - 1;
    if (n < 0 || n >= ctx.settings.rules.length) return null;
    return Note('🗑️ Rule removed: ${ctx.settings.rules.removeAt(n)}');
  }),
  // ---- money (Nu), habits, focus ----
  Ability('spend add', '[[spend add=<amount in Nu> | <category: food, transport, bills, shopping, fun, health, family, work, other> | <what, short>]]',
      'log money Hiro spent ("I spent 350 on lunch")', (v, ctx) async {
    final p = _split(v);
    final amount = parseAmount(p[0]);
    if (amount == null) return null;
    final s = await ctx.extras.tracker.spend(amount, p.length > 1 ? p[1] : 'other', p.length > 2 ? p.sublist(2).join(' ') : '');
    if (s == null) return null;
    final month = ctx.extras.tracker.spentSince(DateTime(DateTime.now().year, DateTime.now().month));
    final b = ctx.extras.tracker.budget;
    return Note('💸 ${nu(s.amount)} · ${s.cat}${s.what.isNotEmpty ? ' (${s.what})' : ''} · this month ${nu(month)}${b > 0 ? ' / ${nu(b)}' : ''}', soft: true);
  }, raw: true),
  Ability('spend undo', '[[spend undo=last]]', 'remove the last money entry (a mistake)', (v, ctx) async {
    final s = await ctx.extras.tracker.removeLastSpend();
    return s == null ? null : Note('🗑️ Removed ${nu(s.amount)} ${s.cat}');
  }),
  Ability('spend budget', '[[spend budget=<monthly budget in Nu, 0 = none>]]', "set Hiro's monthly budget", (v, ctx) async {
    final a = parseAmount(v) ?? 0;
    ctx.extras.tracker.budget = a;
    await ctx.extras.tracker.save();
    return Note(a > 0 ? '🎯 Monthly budget: ${nu(a)}' : 'Budget removed');
  }),
  Ability('habit done', '[[habit done=<habit, short: water, workout, reading, meditation, walk…>]]', 'mark a habit done today (keeps his streak)', (v, ctx) async {
    final n = await ctx.extras.tracker.habitDone(v);
    return n == 0 ? null : Note('✅ ${v.trim()} · streak $n day${n == 1 ? '' : 's'}${n >= 3 ? ' 🔥' : ''}', soft: true);
  }),
  Ability('habit remove', '[[habit remove=<habit>]]', 'stop tracking a habit', (v, ctx) async {
    return await ctx.extras.tracker.removeHabit(v) ? Note('🗑️ Stopped tracking ${v.trim()}') : null;
  }),
  Ability('focus start', '[[focus start=<minutes, 25 if not said> | <project or task>]]', 'start a focus session (she stays quiet, then cheers)', (v, ctx) async {
    final p = _split(v);
    final mins = (int.tryParse(RegExp(r'\d+').firstMatch(p[0])?.group(0) ?? '') ?? 25).clamp(5, 180);
    ctx.extras.tracker.startFocus(mins, p.length > 1 ? p[1] : 'work');
    ctx.setActivity('work', length: Duration(minutes: mins));
    final r = await ctx.life.addReminder(DateTime.now().add(Duration(minutes: mins)), 'Focus done (${ctx.extras.tracker.session!.project})! Stretch, drink water, 5-minute break 💙');
    if (r != null) await ctx.scheduleReminder(r);
    ctx.onLifeChanged();
    return Note('⏱️ Focus: $mins min on ${ctx.extras.tracker.session!.project}. I\'ll be quiet and cheer when it\'s done!', soft: true);
  }, raw: true),
  Ability('focus stop', '[[focus stop=yes]]', 'end the focus session early', (v, ctx) async {
    final log = await ctx.extras.tracker.endFocus();
    ctx.setActivity('', length: Duration.zero);
    return Note(log == null ? 'Focus stopped.' : '⏱️ Logged ${log.minutes} min on ${log.project}.');
  }),
  // ---- notebook ----
  Ability('note add', '[[note add=<the idea or note> | <tag, optional: idea, business, content, study…>]]', "save something in Hiro's notebook (ideas, business plans, content ideas)", (v, ctx) async {
    final p = _split(v);
    final n = await ctx.extras.addNote(p[0], tag: p.length > 1 ? p[1] : '');
    return n == null ? null : Note('📒 Noted${n.tag.isNotEmpty ? ' (#${n.tag})' : ''}: ${n.text}');
  }, raw: true),
  Ability('note remove', '[[note remove=<note number>]]', 'delete a note', (v, ctx) async {
    final n = await ctx.extras.removeNote(int.tryParse(v) ?? 0);
    return n == null ? null : Note('🗑️ Note removed: ${n.text}');
  }),
  Ability('copy text', '[[copy text=<text to copy, e.g. a caption with hashtags>]]', 'copy text so Hiro can paste it (captions, messages)', (v, ctx) async {
    await Clipboard.setData(ClipboardData(text: v));
    return Note('📋 Copied! Paste it anywhere.');
  }, raw: true),
  // ---- Dzongkha words Hiro teaches ----
  Ability('word add', '[[word add=<Dzongkha word or phrase> | <English meaning>]]', 'learn a Dzongkha word Hiro teaches you', (v, ctx) async {
    final p = _split(v);
    if (p.length < 2) return null;
    final w = await ctx.extras.addWord(p[0], p[1]);
    return w == null ? null : Note('📖 Learned: ${w.dz} = ${w.en}');
  }, raw: true),
  Ability('word remove', '[[word remove=<Dzongkha word>]]', 'forget a word', (v, ctx) async {
    final w = await ctx.extras.removeWord(v);
    return w == null ? null : Note('🗑️ Forgot: ${w.dz}');
  }, raw: true),
  Ability('meaning add', '[[meaning add=<what Hiro says> | <what he actually means>]]',
      'remember how Hiro says something, after he corrects you ("no, I meant…") or explains his words', (v, ctx) async {
    final p = _split(v);
    if (p.length < 2) return null;
    final w = await ctx.extras.addMeaning(p[0], p.sublist(1).join(' | '));
    return w == null ? null : Note('💡 Got it: "${w.dz}" means ${w.en}', soft: true);
  }, raw: true),
  Ability('meaning remove', '[[meaning remove=<what Hiro says>]]', 'forget one of those', (v, ctx) async {
    final w = await ctx.extras.removeMeaning(v);
    return w == null ? null : Note('🗑️ Forgot: "${w.dz}"');
  }, raw: true),
  // ---- places ----
  Ability('place save', '[[place save=<name for where Hiro is right now, e.g. home, office, college>]]', "remember Hiro's current location under a name", (v, ctx) async {
    final pos = ctx.position;
    final p = await ctx.extras.savePlace(v, pos.lat, pos.lon);
    return p == null ? Note("📍 I don't know where you are yet. Turn on location for me in Settings.") : Note('📍 Saved this place as "${p.name}"');
  }, raw: true),
  Ability('place remind', '[[place remind=<saved place name> | <what to remind>]]', 'remind Hiro when he arrives at a saved place', (v, ctx) async {
    final p = _split(v);
    if (p.length < 2) return null;
    if (!ctx.extras.places.any((x) => x.name.toLowerCase() == p[0].toLowerCase())) {
      return Note('📍 I don\'t know "${p[0]}" yet. Go there and tell me "save this place as ${p[0]}".');
    }
    final r = await ctx.extras.addPlaceReminder(p[0], p[1]);
    return r == null ? null : Note('📍 I\'ll remind you at ${r.place}: ${r.text}');
  }, raw: true),
  // ---- music ----
  Ability('music play', '[[music play=<song, artist, album, playlist or mood, e.g. "lofi for studying", "Coldplay", "Bhutanese songs">]]',
      'play music in his music app (it starts playing by itself)', (v, ctx) async {
    final q = v.trim();
    ctx.setActivity('music', length: const Duration(minutes: 4)); // headphones on, swaying
    if (q.isEmpty) {
      await musicKey(ctx.phone, 'play');
      return Note('🎵 Playing', soft: true);
    }
    final app = ctx.settings.musicApp;
    // 1. Songs saved on the phone, in the phone's own Music app. Unless he
    // chose Spotify / YouTube Music / YouTube, she never opens those by herself.
    if (isAndroid && (app == '' || app == 'phone')) {
      final allowed = await ctx.phone.songsAllowed(ask: true);
      if (!allowed) return Note('🎵 Let me see the songs on your phone first: tap Allow when Android asks (Settings → Apps → Yura → Permissions → Music and audio).');
      final local = await playFromPhone(ctx.phone, q, pick: ctx.pickSong);
      if (local != null) return Note('🎵 Playing: $local', soft: true);
      if (anySong(q)) return Note("🎵 There are no songs saved on your phone yet.");
      // A song he named that isn't saved: she finds it on YouTube and plays it.
      final video = await youtubeFirst(songSearch(q));
      if (video != null && await ctx.launcher.openUrl(video)) return Note('🎵 Playing “$q” on YouTube', soft: true);
      final near = closestSong(await ctx.phone.findSongs(''), q);
      final yt = 'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent(q)}';
      return Note('🎵 "$q" isn\'t in your songs.${near == null ? '' : ' Did you mean "${near.title}"? Say "play ${near.title}".'}', url: yt, buttonLabel: '▶ YouTube: $q', soft: true);
    }
    if (app != 'youtube') {
      final pkg = switch (app) { 'spotify' => 'com.spotify.music', 'ytmusic' => 'com.google.android.apps.youtube.music', _ => '' };
      final played = await ctx.phone.playMusic(q, pkg: pkg);
      if (played.isNotEmpty) return Note('🎵 Playing: $q', soft: true);
    }
    // No music app (or he prefers YouTube): the song itself, playing.
    final video = await youtubeFirst(songSearch(q));
    if (video != null && await ctx.launcher.openUrl(video)) return Note('🎵 Playing “$q” on YouTube', soft: true);
    return Note('', url: 'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent(q)}', buttonLabel: '▶ YouTube: $q');
  }, raw: true),
  Ability('music control', '[[music control=pause|play|next|previous]]', 'pause, resume, skip or go back a song (any app)', (v, ctx) async {
    if (!['pause', 'play', 'next', 'previous'].contains(v)) return null;
    await musicKey(ctx.phone, v);
    if (v == 'pause') ctx.setActivity('', length: Duration.zero);
    if (v != 'pause') ctx.setActivity('music', length: const Duration(minutes: 4));
    return Note(switch (v) { 'pause' => '⏸️ Paused', 'play' => '▶️ Playing', 'next' => '⏭️ Next song', _ => '⏮️ Previous song' }, soft: true);
  }),
  Ability('set music', '[[set music=auto|phone|spotify|ytmusic|youtube]]', 'which app plays his music (phone = songs saved on his phone, in its Music app)', (v, ctx) {
    if (!['auto', 'phone', 'spotify', 'ytmusic', 'youtube'].contains(v)) return null;
    ctx.settings.musicApp = v == 'auto' ? '' : v;
    return Note('🎵 Music app: $v');
  }),
  // ---- phone control ----
  Ability('phone torch', '[[phone torch=on|off]]', 'flashlight', (v, ctx) async {
    final ok = await ctx.phone.torch(_on(v));
    return Note(ok ? '🔦 Flashlight ${_on(v) ? 'on' : 'off'}' : '🔦 This phone has no flashlight I can use.');
  }),
  Ability('phone volume', '[[phone volume=up|down|mute|unmute|max|half]]', 'media volume', (v, ctx) async {
    if (!['up', 'down', 'mute', 'unmute', 'max', 'half'].contains(v)) return null;
    await ctx.phone.volume(v);
    return Note('🔊 Volume $v');
  }),
  Ability('phone alarm', '[[phone alarm=<HH:MM 24h> | <label, optional>]]', "set an alarm in the phone's Clock app", (v, ctx) async {
    final p = _split(v);
    final m = RegExp(r'^(\d{1,2})[:.](\d{2})$').firstMatch(p[0]);
    if (m == null) return null;
    final ok = await ctx.launcher.intent('android.intent.action.SET_ALARM', args: {
      'android.intent.extra.alarm.HOUR': int.parse(m.group(1)!),
      'android.intent.extra.alarm.MINUTES': int.parse(m.group(2)!),
      'android.intent.extra.alarm.MESSAGE': p.length > 1 ? p[1] : 'Yura',
      'android.intent.extra.alarm.SKIP_UI': true,
    });
    return Note(ok ? '⏰ Alarm set for ${p[0]}' : "⏰ I couldn't reach the Clock app.");
  }, raw: true),
  Ability('phone timer', '[[phone timer=<minutes> | <label, optional>]]', "start a timer in the phone's Clock app", (v, ctx) async {
    final p = _split(v);
    final mins = double.tryParse(p[0]);
    if (mins == null || mins <= 0) return null;
    final ok = await ctx.launcher.intent('android.intent.action.SET_TIMER', args: {
      'android.intent.extra.alarm.LENGTH': (mins * 60).round(),
      'android.intent.extra.alarm.MESSAGE': p.length > 1 ? p[1] : 'Yura',
      'android.intent.extra.alarm.SKIP_UI': true,
    });
    return Note(ok ? '⏱️ Timer: ${p[0]} min' : "⏱️ I couldn't reach the Clock app.");
  }, raw: true),
  Ability('phone net', '[[phone net=wifi on|wifi off|data on|data off]]', 'turn Wi-Fi or mobile data on or off yourself', (v, ctx) async {
    final m = RegExp(r'^(wifi|wi-fi|data|mobile data)\s+(on|off)$').firstMatch(v.trim().toLowerCase());
    if (m == null) return null;
    final r = await ctx.network(m.group(1)!.contains('w') ? 'wifi' : 'data', m.group(2) == 'on');
    return Note(r);
  }),
  Ability('phone settings', '[[phone settings=wifi|internet|bluetooth|display|brightness|sound|battery|location|dnd|data|hotspot|storage]]',
      "open that settings page (Wi-Fi and mobile data on/off: use phone net instead)", (v, ctx) async {
    final a = settingsPages[v];
    if (a == null) return null;
    final ok = await ctx.launcher.intent(a);
    return Note(ok ? '⚙️ Opened $v settings' : "⚙️ I couldn't open that page.");
  }),
  Ability('wish add', "[[wish add=<the ability, short>]]", "add an ability you don't have yet to your wishlist", (v, ctx) {
    if (v.length > 200 || ctx.settings.wishlist.length >= 50) return null;
    ctx.settings.wishlist.add(v);
    return Note('⭐ Added to wishlist: $v');
  }, raw: true),
  Ability('wish remove', '[[wish remove=<wish number>]]', 'remove a wish', (v, ctx) {
    final n = (int.tryParse(v) ?? 0) - 1;
    if (n < 0 || n >= ctx.settings.wishlist.length) return null;
    return Note('🗑️ Wish removed: ${ctx.settings.wishlist.removeAt(n)}');
  }),
];

/// Her abilities for the brain. With [topics] (what the talk is about), the
/// ones for cooking, money/habits/focus and changing her settings are only
/// listed when the talk is about them, so each message is smaller.
String abilityGuide([String topics = '']) {
  final t = topics.toLowerCase();
  bool listed(Ability a) {
    if (t.isEmpty) return true;
    if (a.id.startsWith('cook ')) return RegExp(r'cook|recipe|dish|next|step|done|ready|repeat|kitchen|food').hasMatch(t);
    if (RegExp(r'^(spend|habit|focus) ').hasMatch(a.id)) return RegExp(r'spen[dt]|paid|money|\bnu\b|budget|habit|streak|water|workout|gym|exercise|read|focus|pomodoro|study|done|finished|undo|remove|delete|stop').hasMatch(t);
    if (a.id.startsWith('set ')) {
      return RegExp(r'\b(set|turn|switch|change|make|stop|start|enable|disable|on|off|speed|slow|slower|fast|faster|voice|pitch|deep|high|roast|swear|polite|free|filter|brief|tiny|hey yura|hands|city|weather|effects|snow|rain|outfit|kira|dress|location|words|caption|scroll|music app|spotify|wrap|messages|lock|screen|again|go easy|savage|mercy|quiet|talk|speak|silent|text only)\b').hasMatch(t);
    }
    return true;
  }
  return abilities.where(listed).map((a) => '${a.line}   (${a.about})').join('\n');
}

Future<List<Note>> runAbilities(List<({String id, String value})> actions, AbilityContext ctx) async {
  final notes = <Note>[];
  for (final a in actions.take(12)) {
    final ability = abilities.where((x) => x.id == a.id).firstOrNull;
    if (ability == null) continue;
    final note = await ability.run(ability.raw ? a.value : a.value.toLowerCase(), ctx);
    if (note != null) notes.add(note);
  }
  await ctx.saveSettings();
  return notes;
}
