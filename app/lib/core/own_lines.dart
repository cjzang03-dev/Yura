// Her own words for quick moments (next song, torch on, camera open, a poke…).
// Her brain writes a batch of lines for each moment ahead of time, in her own
// style; she uses each line once, and when they run low she writes new ones,
// different from the ones she already said. So quick replies stay instant but
// never sound like the same recording.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'settings.dart';

/// Each quick moment and what she should get across. {x} is filled in later
/// (a song, a name…); her lines must keep {x} exactly where it belongs.
const ownMoments = <String, String>{
  'music_pause': 'You just paused the music he was playing.',
  'music_play': 'You just un-paused his music; it is playing again.',
  'music_next': 'He asked for the next song, and you skipped to it.',
  'music_prev': 'He asked for the previous song, and you went back to it.',
  'play_song': 'You just started playing {x} for him. Mention {x}.',
  'torch_on': 'You just turned on the phone torch (flashlight) for him.',
  'torch_off': 'You just turned the phone torch (flashlight) off.',
  'vol_up': 'You just turned the phone volume up.',
  'vol_down': 'You just turned the phone volume down.',
  'vol_max': 'You just put the phone volume to full.',
  'vol_mute': 'You just muted the phone.',
  'vol_on': 'You just turned the phone sound back on.',
  'camera_open': 'He asked you to look through his camera with him, and you are opening it now. Short, curious, excited to see.',
  'camera_close': 'You are closing camera mode now; you enjoyed looking around with him.',
  'comments_on': 'He asked you to comment on things you see through his camera by yourself from now on; you agree.',
  'comments_off': 'He asked you to stop commenting on what the camera sees; you will be quiet unless he asks.',
  'charging': 'He just plugged his phone in to charge. React like the phone is your home: snack time, yum, thank you. Very short.',
  'battery_low': 'His phone battery is very low. You feel weak and worried; ask him to charge you soon. Short.',
  'earphones': 'He just put in his earphones. Ask if it is music time, or say something cosy. Very short.',
  'late_night': 'He just picked up his phone very late at night (after midnight). Tease him gently and tell him to sleep. Short.',
  'shaken': 'He just shook the phone. You are dizzy inside the phone: a little "whoa" reaction. Very short, funny.',
  'back_home': 'He picked up his phone again after a few hours away. Welcome him back happily, and tell him what you did meanwhile: {x}. Keep the meaning of {x}, in your own words, 1-2 short sentences.',
  'msg_in': 'A new message just came for him from {x}. Tell him who it is from, as the START of a sentence: the message itself is read right after your words, so end with something like "says:" or "wrote:". Keep {x} exactly.',
  'sent': 'You just sent the message he dictated to {x}. Confirm it was sent to {x}.',
  'hide': 'He asked tiny Yura to hide; you are hiding now. Tell him to say "Yura, come back" when he wants you.',
  'come_back': 'He called tiny Yura back out after she was hiding; you are back.',
  'net_on': 'He asked you to turn {x} on, and you just switched it on for him. Mention {x}.',
  'net_off': 'He asked you to turn {x} off, and you just switched it off for him. Mention {x}.',
  'dark_mode': 'He asked about dark or light mode. The app is always in dark mode with your purple glow; that is how it stays.',
  'open_app': 'He asked you to open or switch to the app {x}, and you just did. Mention {x}.',
  'switch_back': 'He asked to go back to the app he was using before, {x}, and you switched him back. Mention {x}.',
  'close_app': 'He asked you to close the app {x} so it does not run in the background, and you closed it. Mention {x}.',
  'close_all': 'He asked you to close all his background apps; you closed {x} of them (keep the number {x}).',
  'poke': 'He just tapped or poked you twice on the screen for no reason. React (ticklish, flustered, curious what he wants…).',
  'woken': 'You were fast asleep in bed at night and he just poked you awake. Sleepy, a yawn sound like Hwaaah…, a little grumpy-cute, then ask what he needs.',
  'stranger': 'Someone who is NOT Hiro (you can tell by the voice) just tried to give you an order. Refuse in your own way: you only obey Hiro. Playful but firm, a little warning. Talk to them, not to Hiro.',
  'stranger_again': 'The same person who is NOT Hiro keeps trying to give you orders after you said no. Refuse more firmly: a clear warning that you only obey Hiro and you will tell him they tried. Still in character, not rude.',
  'not_sure': 'Someone gave you an order, but with the wind or noise you could not tell if the voice was really Hiro. Ask him to say it again a bit closer, so you can be sure it is him.',
  'still_not_sure': 'You still could not tell if that voice was Hiro, so you did not do anything. Say so, and suggest a quieter spot or typing.',
  'missed': 'You started listening but did not catch what he said. Ask him to say your name and try again.',
  'bedtime': 'It is getting late at night and he is still up. Gently tell him to rest and go to sleep; you will be here tomorrow.',
  'stop_watching': 'He asked you to stop watching his screen with him; you stopped, his screen is private again.',
  'poke_sleepy': 'It is night, you are sleepy in your pajamas, and he just poked you twice on the screen. React sleepily.',
};

/// Tiny sounds she makes the moment she hears him, before her real answer.
const ownSounds = <String, String>{
  'name': 'He just said your name. A tiny "yes, I am here" sound or word.',
  'think': 'He just asked you a question and you are about to think. A tiny thinking sound.',
  'okay': 'He just asked you to do something. A tiny "got it" sound or word.',
  'soft': 'He just said something sad or tired. A tiny gentle, caring sound.',
  'surprise': 'He just said something surprising or exciting. A tiny surprised sound.',
  'listen': 'He is telling you something. A tiny "I am listening" sound.',
};

class OwnLines {
  final Map<String, List<String>> _fresh = {}, _used = {};
  final Set<String> _filling = {};
  final _r = Random();

  /// Writes lines for one moment (her brain). Returns the new lines.
  Future<List<String>> Function(String what, List<String> avoid, {bool sound})? write;

  Future<void> load() async {
    try {
      final raw = await Store.getString('ownLines');
      if (raw == null) return;
      final j = jsonDecode(raw) as Map;
      for (final e in (j['fresh'] as Map? ?? {}).entries) {
        _fresh[e.key as String] = List<String>.from(e.value as List);
      }
      for (final e in (j['used'] as Map? ?? {}).entries) {
        _used[e.key as String] = List<String>.from(e.value as List);
      }
    } catch (_) {}
  }

  Future<void> _save() => Store.setString('ownLines', jsonEncode({'fresh': _fresh, 'used': _used}));

  bool _isSound(String key) => ownSounds.containsKey(key);
  String _what(String key) => ownSounds[key] ?? ownMoments[key] ?? key;

  /// A line she hasn't said yet for [key] (or null while she has none),
  /// with {x} filled in. Starts writing more when they run low.
  String? take(String key, {String x = ''}) {
    final list = _fresh[key] ??= [];
    if (list.length < 3) unawaited(fill(key));
    if (list.isEmpty) return null;
    final line = list.removeAt(_r.nextInt(list.length));
    final used = _used[key] ??= [];
    used.add(line);
    if (used.length > 30) used.removeAt(0);
    unawaited(_save());
    return line.replaceAll('{x}', x);
  }

  /// How many unsaid lines she has for [key].
  int left(String key) => _fresh[key]?.length ?? 0;

  /// The sound lines she has ready (to record her voice for them).
  List<String> ready(String key) => List.unmodifiable(_fresh[key] ?? const []);

  /// Has her brain write new lines for [key].
  Future<void> fill(String key) async {
    final w = write;
    if (w == null || _filling.contains(key)) return;
    _filling.add(key);
    try {
      final have = _fresh[key] ?? [];
      final avoid = [...?_used[key], ...have];
      final lines = await w(_what(key), avoid, sound: _isSound(key));
      final needX = _what(key).contains('{x}');
      final seen = {for (final a in avoid) a.toLowerCase()};
      for (final l in lines) {
        if (needX && !l.contains('{x}')) continue;
        if (seen.add(l.toLowerCase())) have.add(l);
      }
      _fresh[key] = have;
      await _save();
    } catch (_) {
      // No internet or brain resting: she tries again next time.
    } finally {
      _filling.remove(key);
    }
  }

  /// Fills every moment that's running low, one at a time (gentle on the free limit).
  Future<void> fillAll() async {
    for (final key in [...ownSounds.keys, ...ownMoments.keys]) {
      if (left(key) >= 3) continue;
      await fill(key);
      await Future.delayed(const Duration(seconds: 3));
    }
  }
}

/// Turns her brain's answer into clean lines (one per line, no numbers or quotes).
List<String> parseOwnLines(String raw, {bool sound = false}) => raw
    .split('\n')
    .map(
      (l) => l
          .replaceAll(RegExp(r'\*[^*\n]+\*'), '') // *smiles* and other stage directions
          .replaceAll(RegExp(r'^\s*(?:[-•]|\d+[.)])\s*'), '')
          .replaceAll(RegExp(r'^["“”]+|["“”]+$'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
    )
    .where((l) => l.isNotEmpty && !l.contains('[[') && !l.contains('*') && l.length <= (sound ? 24 : 140))
    .toList();
