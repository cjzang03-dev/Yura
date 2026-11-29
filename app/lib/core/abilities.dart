// Everything Yura can DO. Each ability's `line` is taught to her brain
// automatically, and `run` carries it out when her reply contains that line.
// To give Yura a new ability, add an entry here.
import 'dart:async';
import 'launcher.dart';
import 'life.dart';
import 'real_voice.dart';
import 'settings.dart';
import 'util.dart';
import 'world.dart';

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
  'call': '<contact name or number>: opens the phone dialer',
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
      if (r.needsContact != null) {
        return Note("💬 WhatsApp is ready, but I don't have ${r.needsContact}'s number, so pick the chat yourself (or tell me the number to save it).",
            url: r.url, buttonLabel: r.label);
      }
      return Note('', url: r.url, buttonLabel: r.label);
    }, raw: true),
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
  Ability('set captions', '[[set captions=on|off]]', 'captions under you', (v, ctx) {
    ctx.settings.captions = _on(v);
    return Note('⚙️ Captions ${ctx.settings.captions ? 'on' : 'off'}');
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
  Ability('set effects', '[[set effects=on|light|off]]', 'weather effects', (v, ctx) {
    if (!['on', 'light', 'off'].contains(v)) return null;
    ctx.settings.fx = v;
    return Note('⚙️ Weather effects → $v');
  }),
  Ability('set glow', '[[set glow=${glowNames.join('|')}]]', 'your colour in normal mode (purple is default)', (v, ctx) {
    if (!glowNames.contains(v)) return null;
    ctx.settings.glow = v;
    return Note('⚙️ Glow colour → $v');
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

String abilityGuide() => abilities.map((a) => '${a.line}   (${a.about})').join('\n');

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
