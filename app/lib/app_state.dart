// The heart of the app: connects Yura's brain, voice, world, memory and plans.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:intl/intl.dart' show DateFormat;
import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';

import 'core/abilities.dart';
import 'core/abilities.dart' as abilities_note show Note;
import 'core/song_player.dart';
import 'core/alarms.dart';
import 'core/brain.dart';
import 'core/launcher.dart';
import 'core/life.dart';
import 'core/location.dart';
import 'core/persona.dart';
import 'core/settings.dart';
import 'core/util.dart';
import 'core/voice.dart';
import 'core/mini.dart';

import 'package:flutter_overlay_window/flutter_overlay_window.dart' show OverlayPosition;

import 'core/wake.dart';
import 'core/hear.dart';
import 'core/voice_id.dart';
import 'core/voice_match.dart';
import 'core/her_day.dart';
import 'core/screen_task.dart';
import 'core/voice_cache.dart';
import 'core/news.dart';
import 'core/device.dart';
import 'core/extras.dart';

import 'dart:typed_data';
import 'dart:io' show Directory, File;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';

import 'core/real_voice.dart';
import 'core/world.dart';
import 'core/scenes.dart';
import 'core/occasions.dart';
import 'core/messages.dart';
import 'core/places.dart';
import 'core/own_lines.dart';

import 'package:flutter/services.dart' show rootBundle, Clipboard, ClipboardData;

const modes = ['normal', 'teacher', 'business', 'translator', 'roast', 'dnd'];

const glowColors = {
  'purple': Color(0xFFA66BFF),
  'pink': Color(0xFFFF6FB5),
  'red': Color(0xFFFF5A6A),
  'blue': Color(0xFF5B8CFF),
  'cyan': Color(0xFF3FD6E8),
  'green': Color(0xFF4EE08A),
  'gold': Color(0xFFF5C14B),
  'white': Color(0xFFE8E6F5),
};
const modeColors = {
  'teacher': Color(0xFF4DA3FF),
  'business': Color(0xFFF5C14B),
  'translator': Color(0xFF3FDC8F),
  'roast': Color(0xFFFF8A3D),
  'dnd': Color(0xFF8A85A0),
};

/// Her glow while she talks in a mood; back to the mode colour after.
const moodColors = {
  'happy': Color(0xFFFF7EC8), // pink
  'laugh': Color(0xFFFFC857), // warm gold
  'tease': Color(0xFFFF4FA3), // hot pink
  'gentle': Color(0xFFC9B6FF), // soft lavender
  'serious': Color(0xFF7B4DFF), // deep violet
  'thinking': Color(0xFF7FE3F0), // pale cyan
  'sleepy': Color(0xFF9483C8), // dim purple (still easy to see)
  'sing': Color(0xFFFF9BD5), // soft pink: she's singing
};

class ChatItem {
  final String role; // hiro | yura | note
  String text;
  final int at;
  final String? url, button;
  final bool soft, error;
  ChatItem(this.role, this.text, {int? at, this.url, this.button, this.soft = false, this.error = false}) : at = at ?? DateTime.now().millisecondsSinceEpoch;
  Map<String, dynamic> toJson() => {'role': role, 'text': text, 'at': at};
  static ChatItem fromJson(Map<String, dynamic> j) => ChatItem(j['role'], j['text'], at: j['at']);
}

const _errors = {
  'nokey': "Humph, I can't think without my brain key, Hiro. Open Settings and paste your free Groq or Gemini key first.",
  'badkey': "That key doesn't seem to work. Could you check it in Settings? Copy it again from console.groq.com or aistudio.google.com/apikey.",
  'quota': "My free brain messages are used up for now, on both Groq and Google. They refill in a few hours. Opening apps, music and reminders still work. If it keeps happening, send my builder the Details line.",
  'credits': 'My Claude brain is out of credits, Hiro. Top up at console.anthropic.com, or switch me back to Gemini in Settings.',
  'busy':
      "Google's free brain is very busy right now, even my backups. Give me a minute and ask again? Simple things like opening apps and reminders still work.",
  'model': "My brain can't reach a working model right now. Open the chat and send my builder a screenshot of the Details line, please.",
  'offline': "I can't reach the internet right now. Check your connection and try again.",
  'blocked': "I can't answer that one, Hiro. Let's talk about something else?",
  'empty': 'Hmm… my mind went blank for a second. Can you say that again?',
  'region': "Google says its free Gemini brain isn't allowed from this country or network yet. Tell my builder; we'll find another way.",
  'other': 'Something went wrong in my head. Try again in a moment?',
};

class YuraState extends ChangeNotifier with WidgetsBindingObserver implements AbilityContext {
  @override
  late Settings settings;
  @override
  final Life life = Life();
  @override
  final Launcher launcher = Launcher();
  final Voice voice = Voice();
  final Alarms alarms = Alarms();
  final Weather weather = Weather();
  final Here here = Here();
  bool offline = false;

  bool loaded = false;
  bool locked = false;
  String mode = 'normal';
  String place = 'room';
  List<ChatItem> chat = [];
  bool busy = false, listening = false, speaking = false, happy = false;
  String caption = '';
  bool captionOn = false;
  String partial = '';
  /// What she last heard Hiro say (shown for a few seconds so he knows it reached her).
  String heardText = '';
  int heardAt = 0;
  /// When she listened but heard nothing.
  int missedAt = 0;
  int tab = 0; // 0 chat, 1 today
  final ValueNotifier<int> word = ValueNotifier(0); // ticks on each spoken word

  /* ---------- big Yura's picture, dark mode ---------- */
  final Activity activity = Activity();
  double hearLevel = 0; // how loud Hiro is while she listens (edge glow)
  bool get dark => true; // Yura is always in dark mode
  String get sceneNow => chooseScene(
    now: DateTime.now(),
    sleeping: sleeping,
    pajamas: pajamas,
    kira: wearsKira(settings.outfit, DateTime.now()),
    speaking: speaking,
    listening: listening,
    thinking: busy && !listening,
    missed: missedAt > 0 && DateTime.now().millisecondsSinceEpoch - missedAt < 3500,
    chatting: DateTime.now().millisecondsSinceEpoch - _chatAt < chatLinger.inMilliseconds,
    atDesk: _atDesk,
    hoodie: hoodieTime(DateTime.now()),
    mode: mode,
    activity: activity,
  );

  @override
  void setActivity(String kind, {int step = 0, Duration length = const Duration(minutes: 20)}) {
    activity
      ..kind = kind
      ..step = step
      ..until = DateTime.now().add(length);
    notifyListeners();
  }

  // Test overrides (Settings → Test weather, season and time)
  String testWeather = '', testSeason = '', testTime = '', testFestive = '';
  int _holdPlaceUntil = 0;
  int _lastActive = DateTime.now().millisecondsSinceEpoch, _sessionStart = DateTime.now().millisecondsSinceEpoch;
  final List<Timer> _timers = [];
  Timer? _captionTimer;

  String get device => isAndroid ? 'phone' : 'laptop';

  /* ---------- world ---------- */
  String get time {
    if (testTime.isNotEmpty) return testTime;
    final now = DateTime.now();
    if (weather.sunrise != null && weather.sunset != null) {
      return now.isAfter(weather.sunrise!) && now.isBefore(weather.sunset!) ? 'day' : 'night';
    }
    return now.hour >= 6 && now.hour < 18 ? 'day' : 'night';
  }

  String get season => testSeason.isNotEmpty ? testSeason : seasonNow();
  String get weatherKind => testWeather.isNotEmpty ? testWeather : weather.kind;
  List<String> get visitable => places.values.where((p) => p.canVisit(time)).map((p) => p.id).toList();

  Color get glow => modeColors[mode] ?? glowColors[settings.glow] ?? glowColors['purple']!;

  /// The mood she's talking in right now ('' when quiet).
  String _talkMood = '';
  String get talkMood => _talkMood;

  /// Her glow this moment: the mood's colour while she talks, else the mode's.
  Color get moodGlow => (_saying ? moodColors[_talkMood] : null) ?? glow;

  bool setPlace(String id, {bool hold = false}) {
    final p = places[id];
    if (p == null || !p.canVisit(time)) return false;
    if (hold) _holdPlaceUntil = DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch;
    if (place == id) return true;
    place = id;
    Store.setString('place', id);
    notifyListeners();
    return true;
  }

  void setMode(String m) {
    if (!modes.contains(m)) return;
    mode = m;
    Store.setString('mode', m);
    final want = modePlaces[m];
    if (want != null && places.containsKey(want)) setPlace(want);
    notifyListeners();
  }

  /* ---------- start ---------- */
  /* ---------- tiny Yura and "Hey Yura" ---------- */
  final mini = Mini();
  final wakeWords = WakeWord();
  final ear = SmartEar();
  final voiceId = VoiceId();

  /// One clip of his voice for learning it (she isn't listening for "Yura" meanwhile).
  Future<Uint8List?> recordForVoice() async {
    await wakeWords.pause();
    try {
      return await ear.listen();
    } finally {
      unawaited(wakeWords.resume());
    }
  }

  /// "Use my voice" on the PIN pad: he says anything; true if it's surely him.
  Future<bool> voiceUnlock() async {
    if (!voiceId.learned) return false;
    final clip = await recordForVoice();
    if (clip == null) return false;
    return await voiceId.check(clip, wav: true, clearDb: ear.lastClearDb) == VoiceVerdict.him;
  }

  /// Learns his voice from a few clips (WAV). Null when done, or what went wrong.
  Future<String?> learnVoice(List<Uint8List> clips) async {
    final prints = <List<double>>[];
    for (final c in clips) {
      final p = await voiceId.printOf(c, wav: true);
      if (p != null) prints.add(p);
    }
    if (prints.length < 3) return voiceId.problem.isNotEmpty ? "My voice checker didn't start: ${voiceId.problem}" : "I couldn't hear enough. Let's try again somewhere quiet.";
    // Only the lines that agree with each other (someone else or a loud
    // noise in one line would spoil his voiceprint).
    final all = averagePrint(prints);
    final good = [for (final p in prints) if (voiceLikeness(p, all) >= 0.5) p];
    if (good.length < 5) return "Some lines didn't sound alike (noise, or someone else talking?). Let's try again somewhere quiet, only you talking.";
    await voiceId.save(averagePrint(good));
    settings.onlyMyVoice = true;
    await saveSettings();
    return null;
  }
  @override
  final Extras extras = Extras();
  /// Her own self-written lines for quick moments.
  final own = OwnLines();
  @override
  Device get phone => _phone;
  final _phone = Device();
  @override
  ({double? lat, double? lon}) get position => (lat: here.lat, lon: here.lon);
  ({int level, bool charging})? battery;
  String _atPlace = '';
  bool inBackground = false;
  bool _talkWhenBack = false;
  bool _toldMini = false;

  /// Bring Yura's screen to the front (from tiny Yura or "Hey Yura").
  Future<void> bringToFront() async {
    if (!isAndroid) return;
    try {
      await const AndroidIntent(
        action: 'android.intent.action.MAIN',
        category: 'android.intent.category.LAUNCHER',
        package: 'com.hiro.yura',
        componentName: 'com.hiro.yura.MainActivity',
        flags: [Flag.FLAG_ACTIVITY_NEW_TASK, Flag.FLAG_ACTIVITY_REORDER_TO_FRONT],
      ).launch();
    } catch (_) {}
  }

  void _called() {
    // Tapped tiny Yura or said "Hey Yura": she listens right away, where Hiro is.
    // (In another app she stays there as tiny Yura, so reels keep playing.)
    if (listening || busy) return;
    unawaited(() async {
      await _overLockIfLocked();
      await talk(); // no beep: her listening pose is the sign
    }());
  }

  Future<void> startWakeWord() async {
    if (!settings.wakeWord) {
      await wakeWords.stop();
      return;
    }
    await wakeWords.start(
      beforeListen: () => phone.quietBeep(),
      voice: voice,
      lang: settings.listen,
      onWake: _called,
      onCommand: (t) async {
        // Only his voice: the words are obeyed only when that sound was surely him.
        if (_voiceLock) {
          final v = DateTime.now().difference(_burstAt) < const Duration(seconds: 15) ? _burstVerdict : null;
          _burstVerdict = null;
          if (v == VoiceVerdict.stranger) return unawaited(_turnAway());
          // A loud reel or song playing makes his voice harder to tell: small
          // things anyone could undo (scroll, pause, skip) she still does.
          if (v != VoiceVerdict.him && !(v == VoiceVerdict.unsure && harmlessCommand(t))) {
            // Not sure (or no recording to check): he says it again, and she checks that.
            await _overLockIfLocked();
            return _notSure();
          }
        }
        _heard(t);
        await _overLockIfLocked();
        await send(t, fromVoice: true);
      },
      busy: () => listening || busy || speaking || _saying || locked,
      openTalk: () => openTalk,
      isHim: _isHim,
      // "Yura, stop" / "Yura, wait" while she talks: she stops and listens.
      talking: () => (speaking || _saying) && !listening,
      // "Only answer my voice": someone else (or the TV) saying "Yura" gets no
      // orders through; if they called her, she turns them away herself.
      notHim: (pcm, clearDb) async {
        _burstVerdict = null;
        if (!_voiceLock) return false;
        _burstVerdict = await voiceId.check(pcm, clearDb: clearDb);
        _burstAt = DateTime.now();
        return _burstVerdict == VoiceVerdict.stranger;
      },
      onStranger: (_) => unawaited(_turnAway()),
      onStop: () async {
        await stopAll();
        await Future.delayed(const Duration(milliseconds: 300));
        await talk(continuing: true);
      },
      // Groq's ears check short sounds for her name: no beeps, and it hears
      // "Yura" with his accent far better than the phone's speech recognition.
      check: settings.groqKey.isEmpty
          ? null
          : (wav) => groqHear(settings, wav, nameOnly: true, hints: 'He is calling his assistant Yura: "Hey Yura", "Yura, ...".'),
    );
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (inBackground) return;
      inBackground = true;
      _awaySince = DateTime.now();
      unawaited(Store.setString('awaySince', '${_awaySince!.millisecondsSinceEpoch}')); // also for the next time the app opens
      _startAppWatch();
      if (!tinyHidden) unawaited(_showMini());
    } else if (state == AppLifecycleState.resumed) {
      inBackground = false;
      // Shown while the phone is locked (an alarm, or the screen came back on):
      // only Yura, never the chat, until he unlocks.
      if (isAndroid && !overLock) {
        unawaited(phone.isLocked().then((l) {
          if (l && !overLock) {
            overLock = true;
            _lockActive = DateTime.now();
            _watchLock();
            notifyListeners();
          }
        }));
      }
      _asleepIfLate();
      _welcomeBack();
      _stopAutoScroll();
      Future.delayed(const Duration(seconds: 2), _maybeBrief);
      _appTimer?.cancel();
      mini.hide();
      if (_talkWhenBack) {
        _talkWhenBack = false;
        Future.delayed(const Duration(milliseconds: 400), () {
          if (!listening && !busy) talk();
        });
      }
    }
  }

  DateTime? _awaySince;

  /// Back after a while (opening the app, or returning to it after 10+
  /// minutes, while she's awake): she waves at the door for a moment, then goes
  /// back to what she was doing.
  static const welcomeAfter = Duration(minutes: 10);
  void _welcomeBack() {
    final since = _awaySince;
    _awaySince = null;
    final h = DateTime.now().hour;
    if (since == null || sleeping || pajamas || h < 7 || bedtimeAt(DateTime.now())) return;
    if (DateTime.now().difference(since) < welcomeAfter) return;
    setActivity('welcome', length: const Duration(seconds: 3));
    Future.delayed(const Duration(milliseconds: 3200), notifyListeners);
  }

  /// Losar, Tshechu and Dashain move every year: she looks up this year's
  /// (and, from November, next year's) dates on the web once, and keeps them.
  Future<void> _learnFestivals() async {
    try {
      final saved = jsonDecode(await Store.getString('festivals') ?? '{}') as Map<String, dynamic>;
      learnedDays.addAll(saved.map((k, v) => MapEntry(k, '$v')));
      if (!settings.hasBrain) return;
      final now = DateTime.now();
      final tried = int.tryParse(await Store.getString('festivalsTried') ?? '') ?? 0;
      if (now.millisecondsSinceEpoch - tried < 7 * 24 * 3600 * 1000) return; // at most once a week
      for (final year in [now.year, if (now.month >= 11) now.year + 1]) {
        if (learnedDays.keys.any((k) => k.startsWith('$year-') && learnedDays[k]!.startsWith('Losar'))) continue;
        await Store.setString('festivalsTried', '${now.millisecondsSinceEpoch}');
        final found = await lookUpFestivals(settings, year);
        if (found.isEmpty) continue;
        learnedDays.addAll(found);
        await Store.setString('festivals', jsonEncode(learnedDays));
      }
    } catch (_) {
      // No internet or brain resting: she tries again next week.
    }
  }

  /* ---------- camera mode: she sees what his camera sees ---------- */
  /// True while the camera page is open; [cameraShot] takes a picture from it.
  bool cameraOn = false;
  Future<Uint8List?> Function()? cameraShot;
  /// She comments by herself now and then (on, until Hiro says "comments off";
  /// remembered for next time).
  bool get cameraComments => settings.cameraComments;
  /// Set when Hiro asks to open the camera by voice; the screen opens it.
  final ValueNotifier<int> openCamera = ValueNotifier(0);
  final ValueNotifier<int> closeCamera = ValueNotifier(0);
  /// Screens by voice ('chat', 'today', 'settings', 'close'): the home screen does it.
  final ValueNotifier<String> screenAsk = ValueNotifier('');
  void _askScreen(String what) {
    screenAsk.value = '';
    screenAsk.value = what;
  }
  DateTime _lastComment = DateTime(2000);
  void setCameraComments(bool on) {
    settings.cameraComments = on;
    _lastComment = DateTime(2000);
    unawaited(saveSettings());
    notifyListeners();
  }

  /// In camera mode they're out together, talking: for a while after she or
  /// he last spoke, he can just talk, without "Yura" first.
  ///
  /// Not only in camera mode: right after they talked, she knows he's still
  /// talking to her. With his voice learned: a minute, anywhere, and only his
  /// voice counts. Without it: 25 s, and only with Yura on screen (videos in
  /// other apps would set her off).
  bool get openTalk {
    // (From when she FINISHED talking: a long answer mustn't use up the time.)
    final last = DateTime.fromMillisecondsSinceEpoch([_sayAt.millisecondsSinceEpoch, _saidEndAt.millisecondsSinceEpoch, _lastActive].reduce(max));
    final since = DateTime.now().difference(last);
    if (cameraOn && !inBackground) return since < const Duration(seconds: 90);
    if (mode == 'dnd' || locked) return false;
    final knowsHim = settings.onlyMyVoice && voiceId.learned;
    if (!knowsHim && inBackground) return false;
    return since < Duration(seconds: knowsHim ? 60 : 25);
  }

  /// Without her name: only when it's clearly his voice (if she knows it).
  Future<bool> _isHim(Uint8List pcm) async {
    if (!_voiceLock) return true;
    return await voiceId.isHim(pcm, clearDb: 20) == true; // no name: only when sure
  }

  /// "Only answer my voice" is on, and she knows his voice.
  bool get _voiceLock => settings.onlyMyVoice && voiceId.learned;
  VoiceVerdict? _burstVerdict; // what she made of the last "Yura…" she heard
  DateTime _burstAt = DateTime(2000);
  int _strangerTries = 0;
  DateTime _strangerAt = DateTime(2000);

  /// Someone who isn't Hiro tried to give her an order: she says no, in her
  /// own words (firmer if they keep trying), and tells Hiro later.
  Future<void> _turnAway() async {
    final now = DateTime.now();
    if (now.difference(_strangerAt) > const Duration(minutes: 10)) _strangerTries = 0;
    if (now.difference(_strangerAt) < const Duration(seconds: 3)) return; // already answered them
    _strangerAt = now;
    _strangerTries++;
    if (_strangerTries == 1) _addNote('🔒 Someone who isn\'t you tried to give me an order at ${DateFormat('h:mm a').format(now)}. I said no.');
    if (_strangerTries == 3) _addNote('🔒 They kept trying (3 times). I didn\'t do anything they asked.');
    final line = _strangerTries == 1
        ? _own('stranger', "Hm? You're not Hiro. Sorry, I only take orders from him 🔒")
        : _own('stranger_again', "I already said no. Only Hiro gives me orders, and I'll tell him you tried 😤");
    if (inBackground) unawaited(mini.say(line));
    if (!listening) await say(line, mood: _strangerTries == 1 ? 'tease' : 'serious');
  }

  /// She couldn't tell it was him (wind, too short, too far): she asks him to
  /// say it again, once, and checks that. Nothing is done meanwhile.
  Future<void> _notSure() async {
    final line = _own('not_sure', "Hm, I couldn't tell it was you. Say it again, a bit closer?");
    if (inBackground) unawaited(mini.say(line));
    await say(line, mood: 'gentle');
    await talk(continuing: true, again: true);
  }

  final List<String> _cameraLines = [];

  /// What's around him in camera mode (landmarks + map), refreshed as he walks.
  String cameraPlaces = '';
  DateTime _placesAt = DateTime(2000);
  ({double lat, double lon})? _placesPos;
  bool _placesBusy = false;

  /// How long ago Hiro's message before this one was ("3 minutes ago").
  String _lastTalked() {
    final his = chat.where((c) => c.role == 'hiro').toList();
    if (his.length < 2) return 'a long time ago (or never)';
    final m = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(his[his.length - 2].at)).inMinutes;
    if (m < 1) return 'just now (less than a minute ago)';
    if (m < 60) return '$m minute${m == 1 ? '' : 's'} ago';
    final h = m ~/ 60;
    if (h < 48) return '$h hour${h == 1 ? '' : 's'} ago';
    return '${h ~/ 24} days ago';
  }

  /// Her own last spoken lines (chat and quick replies), newest last.
  List<String> _recentYura() => [
    for (final c in chat.reversed.where((c) => c.role == 'yura').take(10).toList().reversed) c.text.length > 140 ? '${c.text.substring(0, 140)}…' : c.text,
  ];

  /// "Home (Thimphu, Bhutan)", or "Thimphu, Bhutan, near Tashichho Dzong".
  String _whereText() {
    final near = nearLandmark(here.lat, here.lon);
    final base = _atPlace.isNotEmpty ? '$_atPlace (${here.place})' : here.place;
    return near.isEmpty || base.isEmpty ? base : '$base, $near';
  }

  Future<void> refreshCameraPlaces() async {
    if (!cameraOn || !settings.followLocation || !isAndroid || _placesBusy) return;
    _placesBusy = true;
    try {
      final p = await here.precise();
      if (p == null || !cameraOn) return;
      final last = _placesPos;
      final moved = last == null || distanceM(last.lat, last.lon, p.lat, p.lon) > 120;
      if (!moved && DateTime.now().difference(_placesAt).inMinutes < 10 && cameraPlaces.isNotEmpty) return;
      var osm = <NearPlace>[];
      try {
        osm = await osmNear(p.lat, p.lon);
      } catch (_) {/* offline: the built-in landmarks still work */}
      if (!cameraOn) return;
      cameraPlaces = placesText(p.lat, p.lon, osm, town: here.place);
      _placesPos = p;
      _placesAt = DateTime.now();
    } finally {
      _placesBusy = false;
    }
  }

  /// Called every few seconds by the camera page: when comments are on, she
  /// looks and says something now and then (or stays quiet if nothing's new).
  Future<void> cameraTick() async {
    if (cameraOn && DateTime.now().difference(_placesAt).inSeconds >= 45) unawaited(refreshCameraPlaces());
    if (!cameraOn || !cameraComments || busy || listening || speaking || cameraShot == null) return;
    if (DateTime.now().difference(_lastComment).inSeconds < 40) return;
    _lastComment = DateTime.now();
    final shot = await cameraShot!();
    if (shot == null || !cameraOn) return;
    try {
      final raw = await think(
        settings: settings,
        system: (
          stable: 'You are Yura, Hiro\'s cute tsundere AI friend (proud, a bit sharp, secretly caring; no *actions*, only words). '
              'You are out with him and see what his phone camera sees. React like a friend walking next to him: ONE short line (max 14 words), playful, sometimes a question. '
              'Find something to say about almost anything (a colour, the sky, a sign, a dog, the road, the mood). Reply exactly SKIP only if the picture is dark, blurry, or the same view as your last line. Do not repeat: ${_cameraLines.join(' | ')}',
          context: cameraPlaces,
        ),
        history: [(role: 'hiro', text: 'What do you think of this?')],
        image: shot,
      );
      final line = raw.replaceAll(RegExp(r'\[\[[^\]]*\]\]\s*'), '').trim();
      if (line.isEmpty || line.toUpperCase().startsWith('SKIP') || !cameraOn) return;
      _cameraLines.add(line);
      if (_cameraLines.length > 6) _cameraLines.removeAt(0);
      chat.add(ChatItem('yura', line));
      _saveChat();
      await say(line, mood: 'happy');
    } catch (_) {
      // Eyes resting or no internet: she just keeps quiet.
    }
  }

  final _rand = Random();

  /// True after "Yura, hide": tiny Yura stays away until "Yura, come back".
  bool tinyHidden = false;

  Future<void> _showMini() async {
    if (!settings.miniYura || locked) return;
    final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    if (view != null) {
      final size = view.physicalSize / view.devicePixelRatio;
      mini.start = OverlayPosition(size.width / 2 - 48, size.height - 140 - 34);
    }
    await mini.show();
    _app = ''; // she checks which app is open again and hops onto it
    _syncMini();
    if (mini.lastError.isNotEmpty && !_toldMini) {
      _toldMini = true;
      _addNote('💙 Tiny Yura couldn\'t come out: allow "Display over other apps" in Settings → 🔒 Privacy & permissions.');
    }
  }

  /* ---------- which app is open, and "Watch with me" ---------- */
  Timer? _appTimer;
  String? _homeApp;
  String _app = '', _appKind = 'other';
  DateTime _lastLook = DateTime(2000);
  int _lastShot = 0;
  final List<String> _recentLines = [];
  bool watching = false;

  void _startAppWatch() {
    _appTimer?.cancel();
    _app = '';
    if (!isAndroid) return;
    _appTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) => _checkApp());
  }

  DateTime _lastMood = DateTime(2000);
  int _noApp = 0;
  bool _toldUsage = false;
  final Map<String, ({double x, double y})> appSpots = {};

  Future<void> _loadAppSpots() async {
    try {
      final raw = await Store.getString('appSpots');
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      for (final k in j.keys) {
        appSpots[k] = (x: (j[k]['x'] as num).toDouble(), y: (j[k]['y'] as num).toDouble());
      }
    } catch (_) {}
  }

  bool _miniMusic = false;

  Future<void> _checkApp() async {
    if (!inBackground) return;
    _homeApp ??= await phone.homeApp();
    final pkg = await phone.foregroundApp();
    // Without "Usage access" she can't tell which app is open, so she can't
    // hop onto apps or fall when one closes. Tell Hiro once (it's lost when the app is reinstalled).
    if (pkg == null && settings.appAware && !_toldUsage && ++_noApp >= 4 && !await phone.hasUsageAccess()) {
      _toldUsage = true;
      unawaited(mini.say("I can't see which app is open, so I can't hop on apps 🥺 Open Yura → Settings → 🔒 Privacy → allow Usage access!"));
      _addNote('💙 Tiny Yura needs "Usage access" to hop onto apps and fall when they close. Turn it on in Settings → 🔒 Privacy & permissions.');
    }
    if (pkg != null) _noApp = 0;
    if (pkg != null && pkg != _app) {
      _app = pkg;
      _appKind = appKind(pkg, _homeApp);
      // The apps he's been in (newest first), for "switch back". Never private apps.
      if (!const ['home', 'private'].contains(_appKind) && pkg != _ownPkg) {
        _appTrail
          ..remove(pkg)
          ..insert(0, pkg);
        if (_appTrail.length > 8) _appTrail.removeLast();
      }
      if (!const ['video', 'social'].contains(_appKind)) _stopAutoScroll();
      final saved = appSpots[pkg];
      if (settings.appAware) unawaited(mini.app(_appKind, pkg: pkg, spot: saved));
    }
    // Tiny Yura's moods: battery, music (she dances), cold, sleepy.
    // Music is checked every time, so she starts and stops dancing with it;
    // sound from reels and videos isn't music for dancing (her own songs are).
    // (Her own voice plays as media too: while she talks or listens it isn't music.)
    final music = songPlayer.playing || (!const ['video', 'social'].contains(_appKind) && !_saying && !speaking && !listening && await phone.musicPlaying());
    if (music != _miniMusic || DateTime.now().difference(_lastMood).inSeconds >= 12) {
      _miniMusic = music;
      _lastMood = DateTime.now();
      final b = await phone.battery();
      unawaited(
        mini.mood({
          'battery': b?.level ?? -1,
          'charging': b?.charging ?? false,
          'music': music,
          'temp': weather.temp ?? 99,
          'city': weather.city,
          'hour': DateTime.now().hour,
          'outfit': tinyOutfit(now: DateTime.now(), kira: wearsKira(settings.outfit, DateTime.now()), season: season),
          'weather': weatherKind,
        }),
      );
    }
    // "Watch with me": now and then she looks at the screen and reacts.
    // Only video and reels apps: never chats, browsers, searches or other apps.
    if (watching && !busy && const ['video', 'social'].contains(_appKind) && DateTime.now().difference(_lastLook).inSeconds >= 90) {
      _lastLook = DateTime.now();
      final shot = await phone.look();
      if (shot == null) return;
      if ((shot.length - _lastShot).abs() < shot.length * 0.02) return; // same picture as before: nothing new
      _lastShot = shot.length;
      final line = await reactToScreen(settings, shot, _app, _recentLines);
      if (line != null && inBackground) {
        _recentLines.add(line);
        if (_recentLines.length > 6) _recentLines.removeAt(0);
        unawaited(mini.say(line));
      }
    }
  }

  Future<bool> startWatching() async {
    if (!isAndroid) return false;
    watching = await phone.startWatching();
    notifyListeners();
    return watching;
  }

  Future<void> stopWatching() async {
    await phone.stopWatching();
    watching = false;
    notifyListeners();
  }

  void _syncMini() {
    if (!inBackground) return;
    mini.pose(
      sleeping
          ? 'sleep'
          : listening
          ? 'listen'
          : busy
          ? 'think'
          : speaking
          ? 'talk'
          : 'idle',
    );
  }

  /// After a talk she stays with him a little, then goes back to what she was doing.
  static const chatLinger = Duration(seconds: 20);
  int _chatAt = 0;
  Timer? _chatTimer;
  /// She went to her desk to think, so she answers from there.
  bool _atDesk = false;

  @override
  void notifyListeners() {
    if (busy && !listening) _atDesk = true;
    if (!listening && !busy && !speaking && DateTime.now().millisecondsSinceEpoch - _chatAt >= chatLinger.inMilliseconds) _atDesk = false;
    if (listening || busy || speaking) {
      _chatAt = DateTime.now().millisecondsSinceEpoch;
      _chatTimer?.cancel();
      _chatTimer = Timer(chatLinger + const Duration(milliseconds: 200), notifyListeners);
    }
    super.notifyListeners();
    _syncMini();
  }

  Future<void> init() async {
    settings = await SettingsStore.load();
    WidgetsBinding.instance.addObserver(this);
    if (isAndroid) {
      mini.events.listen((e) {
        if (e is Map && e['spot'] is Map) {
          // Hiro moved tiny Yura in an app: remember that spot for that app.
          final m = e['spot'] as Map;
          appSpots[m['pkg'] as String] = (x: (m['x'] as num).toDouble(), y: (m['y'] as num).toDouble());
          Store.setString(
            'appSpots',
            jsonEncode({
              for (final k in appSpots.keys) k: {'x': appSpots[k]!.x, 'y': appSpots[k]!.y},
            }),
          );
        }
        if (e is Map && e['tap'] == true) _called();
        if (e is Map && e['there'] == true) mini.arrived();
        if (e is Map && e['hidden'] == true) _addNote('Tiny Yura is hiding. She comes back next time you leave the app (or turn her off in Settings).');
      });
    }
    await life.load();
    await extras.load();
    await own.load();
    own.write = _writeOwn;
    // She writes her quick lines and little sounds in the background.
    Future.delayed(const Duration(seconds: 25), () async {
      await own.fillAll();
      for (final k in ownSounds.keys) {
        await _stockReactions(k);
      }
    });
    await _loadAppSpots();
    _briefDay = await Store.getString('briefDay') ?? '';
    _wrapDay = await Store.getString('wrapDay') ?? '';
    await here.load();
    chat = (await Store.list('chat')).map(ChatItem.fromJson).toList();
    mode = modes.contains(await Store.getString('mode')) ? (await Store.getString('mode'))! : 'normal';
    final savedPlace = await Store.getString('place');
    if (savedPlace != null && places.containsKey(savedPlace)) place = savedPlace;
    locked = settings.pinHash != null;
    voice.onWord = () => word.value++;
    voice.onSpeaking = (v) {
      if (!v) _saidEndAt = DateTime.now();
      speaking = v || _saying;
      if (!listening) unawaited(songPlayer.duck(speaking)); // her music goes quiet while she talks
      notifyListeners();
    };
    // Her own music: headphones on while it plays.
    songPlayer.onChange = () {
      if (songPlayer.playing) {
        setActivity('music', length: const Duration(minutes: 6));
      } else if (activity.kind == 'music') {
        setActivity('', length: Duration.zero);
      }
    };
    await voice.init();
    unawaited(launcher.installedApps()); // get the app list ready so "open X" is instant
    await alarms.init();
    // Re-arm alarms (the phone keeps them, but this covers app updates).
    for (final r in life.reminders) {
      await alarms.schedule(r);
    }
    loaded = true;
    await voiceId.load();
    if (settings.onlyMyVoice && voiceId.learned) unawaited(voiceId.ready()); // the model ready before the first "Yura"
    // Opened by a phone restart: once she's listening she slips away
    // (with a PIN she waits for it first).
    _bootStart = isAndroid && await phone.startedAtBoot();
    // Opening the app after a while: she waves at the door.
    final away = int.tryParse(await Store.getString('awaySince') ?? '');
    if (away != null) _awaySince = DateTime.fromMillisecondsSinceEpoch(away);
    _welcomeBack();
    notifyListeners();
    unawaited(refreshWeather());
    unawaited(_learnFestivals());
    phone.onMessage(_onMessage); // who messaged him (once he allows it)
    phone.onMoment(_onMoment); // charger, earphones, back after a while…
    Timer.periodic(const Duration(seconds: 15), (_) => _watchdog());
    // Look at his songs once now, so the first "play …" starts at once.
    if (isAndroid) {
      unawaited(() async {
        try {
          if (await phone.songsAllowed(ask: false)) await phone.findSongs('');
        } catch (_) {}
      }());
    }
    _timers
      ..add(Timer.periodic(const Duration(seconds: 5), (_) => _checkReminders()))
      ..add(Timer.periodic(const Duration(minutes: 5), (_) => _routine()))
      ..add(Timer.periodic(const Duration(minutes: 1), (_) => _checkIns()))
      ..add(Timer.periodic(const Duration(minutes: 20), (_) => refreshWeather()))
      ..add(Timer.periodic(const Duration(minutes: 30), (_) => updateLocation(ask: false)))
      ..add(Timer.periodic(const Duration(minutes: 1), (_) => notifyListeners())); // day/night, clock
    Future.delayed(const Duration(seconds: 4), _routine);
    _checkReminders();
  }

  @override
  Future<void> refreshWeather() async {
    try {
      final useGps = settings.followLocation && here.lat != null;
      await weather.refresh(lat: useGps ? here.roughLat : settings.lat, lon: useGps ? here.roughLon : settings.lon, name: useGps ? here.town : settings.city);
    } catch (_) {
      /* offline: keep last */
    }
    if (!places[place]!.canVisit(time)) setPlace('room');
    notifyListeners();
  }

  /* ---------- PIN ---------- */
  String _hash(String pin, String salt) => sha256.convert(utf8.encode('$salt:$pin')).toString();
  bool checkPin(String pin) => settings.pinHash == null || _hash(pin, settings.pinSalt ?? '') == settings.pinHash;
  Future<void> setPin(String? pin) async {
    if (pin == null) {
      settings.pinHash = null;
      settings.pinSalt = null;
    } else {
      final salt = List.generate(8, (_) => Random.secure().nextInt(256).toRadixString(16)).join();
      settings.pinSalt = salt;
      settings.pinHash = _hash(pin, salt);
    }
    await saveSettings();
    notifyListeners();
  }

  /// Refreshes where Hiro is (asks permission the first time).
  Future<void> updateLocation({bool ask = true}) async {
    if (!settings.followLocation || !isAndroid) return;
    if (await here.update(ask: ask)) {
      await refreshWeather();
      // Arrived at a place Hiro named? Give any reminders waiting there.
      final at = extras.nearest(here.lat, here.lon)?.name ?? '';
      if (at.isNotEmpty && at != _atPlace) {
        for (final r in await extras.arrived(at)) {
          final line = '📍 You\'re at $at: ${r.text}';
          _addNote(line);
          unawaited(alarms.showNow('Yura 📍 $at', r.text));
        }
      }
      _atPlace = at;
      notifyListeners();
    }
  }

  bool _bootStart = false;

  void unlock() {
    _asleepIfLate(fresh: true);
    // Once: teach her his voice, so only he can give her orders.
    if (!voiceId.learned) {
      // (After her ears got sharper, his old voiceprint doesn't fit: once more.)
      final tip = voiceId.relearn ? 'voiceTip2' : 'voiceTip';
      unawaited(Store.getString(tip).then((done) {
        if (done != null) return;
        unawaited(Store.setString(tip, '1'));
        _addNote(voiceId.relearn
            ? '🎙️ My ears got sharper! Teach me your voice once more, so I obey only you: Settings → "Only answer my voice" (8 short lines).'
            : '🎙️ Want me to listen only to you? Settings → "Only answer my voice": read 8 short lines once.');
      }));
    }
    unawaited(startWakeWord()); // "Hey Yura" (starts while the app is open, so Android allows the microphone)
    if (_bootStart) {
      _bootStart = false;
      Future.delayed(const Duration(seconds: 4), () => phone.toBack());
    }
    locked = false;
    unawaited(updateLocation());
    if (chat.isEmpty || DateTime.now().millisecondsSinceEpoch - chat.last.at > 3 * 3600 * 1000) {
      _addNote(openingLine());
    }
    notifyListeners();
  }

  /* ---------- talking ---------- */
  /* ---------- sleeping ---------- */
  bool sleeping = false;
  bool pajamas = false; // woken up at night: stays in pajamas until morning
  bool _justWoke = false;
  static final sleepWords = RegExp(r"good ?night|\brest now\b|go to (sleep|bed)|sleep now|time to sleep|nighty? ?night", caseSensitive: false);

  static bool _bedtime() => bedtimeAt(DateTime.now());

  /// Opening Yura late at night: she's already asleep in bed (unless he just talked to her).
  void _asleepIfLate({bool fresh = false}) {
    final quiet = DateTime.now().millisecondsSinceEpoch - _lastActive > 5 * 60 * 1000;
    if (!sleeping && !pajamas && _bedtime() && (fresh || quiet) && !busy && !listening && !speaking) goToSleep();
  }

  void goToSleep() {
    if (sleeping) return;
    sleeping = true;
    if (place != 'room') setPlace('room');
    notifyListeners();
  }

  int _pajamasSince = 0;

  void wake() {
    if (!sleeping) return;
    sleeping = false;
    _justWoke = true;
    pajamas = true; // woken up: drowsy, in her pajamas
    _pajamasSince = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
  }

  /// Hiro double-tapped her. Asleep: she wakes up drowsy in her pajamas.
  /// Awake: a cute little reaction.
  Future<void> poke() async {
    if (busy || listening) return;
    touch();
    if (sleeping) {
      wake();
      var line = own.take('woken');
      if (line == null) {
        await own.fill('woken');
        line = own.take('woken') ?? 'Mmh… Hiro?';
      }
      chat.add(ChatItem('yura', line));
      _saveChat();
      await say(line, mood: 'sleepy');
      return;
    }
    if (speaking) return;
    // Her own reaction, never the same one twice (written by her brain).
    final key = pajamas ? 'poke_sleepy' : 'poke';
    var line = own.take(key);
    if (line == null) {
      await own.fill(key);
      line = own.take(key);
    }
    if (line == null) return; // no brain right now: she just smiles
    chat.add(ChatItem('yura', line));
    _saveChat();
    await say(line, mood: pajamas ? 'sleepy' : 'tease');
  }

  void touch() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastActive > 15 * 60 * 1000) _sessionStart = now;
    _lastActive = now;
  }

  bool _fromVoice = false;

  /// Words the ears should expect (names, Dzongkha he uses).
  String get _hearHints => 'Words: Yura, Hiro, Boss, kuzuzangpo, kadrinchey, la, Thimphu, Paro${extras.words.isEmpty ? '' : ', ${extras.words.take(20).map((w) => w.dz).join(', ')}'}.';

  /// [early]: his words already being written down (started when he paused).
  Future<void> send(String text, {bool fromVoice = false, Uint8List? audio, Future<String?>? early}) async {
    if (audio != null && settings.groqKey.isNotEmpty && !busy) {
      // Groq's Whisper writes down what he said (free, and saves Gemini messages).
      var words = early == null ? null : await early;
      if (words == null || words.isEmpty) words = await groqHear(settings, audio, hints: _hearHints);
      final phantom = words != null && RegExp(r'^\W*(you|thanks for watching!?|subtitles by .*)\W*$', caseSensitive: false).hasMatch(words);
      if (words != null && words.isNotEmpty && !phantom) {
        _heard(words);
        audio = null;
        text = words;
      } else if (words != null || settings.key.isEmpty) { // heard nothing (Whisper sometimes "hears" a stray "you" in silence)
        _addNote("I didn't catch that. Say it again? 💜");
        await _missed();
        return;
      }
    }
    _fromVoice = fromVoice;
    text = text.trim();
    if (fromVoice && audio == null) text = fixName(text);
    if (audio != null) text = '🎤 …';
    if (text.isEmpty || busy) return;
    touch();
    wake();
    busy = true;
    _sayToken++;
    await voice.stop();
    // Her first little reaction, now that she knows what he said (a chime when
    // Gemini still has to listen to the recording).
    if (fromVoice) unawaited(audio != null ? _gotIt() : _react(text));
    final mine = ChatItem('hiro', text);
    chat.add(mine);
    _saveChat();
    notifyListeners();
    // Messages waiting for "yes", and "type: …": her voice answers even over other apps.
    final msg = audio == null && isAndroid ? await _messageQuick(text) : null;
    if (msg != null) {
      chat.add(ChatItem('yura', msg));
      _saveChat();
      busy = false;
      notifyListeners();
      if (inBackground && !settings.voiceout) unawaited(mini.say(msg.length > 90 ? '${msg.substring(0, 88)}…' : msg));
      await say(msg, mood: 'gentle');
      if (fromVoice && draft != null && mode != 'dnd') unawaited(talk(continuing: true)); // listen for his yes
      return;
    }
    // Instant commands (no waiting for her brain): reels, dark mode, torch…
    final quick = audio == null ? await _quick(text) : null;
    if (quick != null) {
      if (quick.isNotEmpty) chat.add(ChatItem('yura', quick));
      _saveChat();
      busy = false;
      notifyListeners();
      if (quick.isNotEmpty) {
        inBackground ? unawaited(mini.say(quick)) : await say(quick, mood: 'happy');
      }
      return;
    }
    // "Watch with me" / "stop watching"
    if (audio == null && RegExp(r'\b(watch (this |it )?(with me|together)|let.?s watch)\b', caseSensitive: false).hasMatch(text)) {
      final ok = await startWatching();
      final line = ok
          ? "Yay, movie time! Go to your anime or reels, I'll sit and watch with you. 🍿"
          : "I can't watch unless Android lets me see the screen. Tap 'Start now' when it asks, okay?";
      chat.add(ChatItem('yura', line));
      _saveChat();
      busy = false;
      notifyListeners();
      await say(line, mood: ok ? 'happy' : 'gentle');
      return;
    }
    if (audio == null && RegExp(r"\b(stop watching|don.?t watch|stop looking)\b", caseSensitive: false).hasMatch(text)) {
      await stopWatching();
      final line = _own('stop_watching', 'Okay, I stopped watching your screen 💜');
      chat.add(ChatItem('yura', line));
      _saveChat();
      busy = false;
      notifyListeners();
      await say(line, mood: 'gentle');
      return;
    }
    // Fast lane: "open Insta" opens straight away, without waiting for her brain.
    var quickApp = isAndroid && audio == null ? openRequest(text) : null;
    if (quickApp != null && overLock && !await unlockPhone()) quickApp = null; // (she'll say it needs unlocking)
    if (quickApp != null) {
      final r = await launcher.openApp(quickApp);
      if (r.error == null && r.url == null) {
        final name = r.label.replaceFirst('Opened ', '');
        final line = _own('open_app', 'Opening $name', x: name);
        chat.add(ChatItem('yura', line));
        chat.add(ChatItem('note', '📲 Opened $name'));
        _saveChat();
        busy = false;
        notifyListeners();
        await say(line, mood: 'happy');
        return;
      }
    }
    battery = await phone.battery();
    // Camera mode: she sees what his camera sees with this message.
    final seen = cameraOn && audio == null && cameraShot != null ? await cameraShot!() : null;
    // News: fresh headlines from free news feeds (no key, saves Google Search).
    final news = audio == null && wantsNews(text) ? headlinesText(await headlines()) : '';
    try {
      // His messages go to her brain only when he asks about them.
      final inbox = isAndroid && audio == null && !overLock && asksAboutMessages(text) && await phone.messagesReady() ? messagesForBrain(await phone.messages(), DateTime.now()) : '';
      // "What's this?", "reply to this post": the words on the screen he's looking at.
      final screen = isAndroid && inBackground && audio == null && !overLock && asksAboutScreen(text) ? await _screenNow() : '';
      final persona = buildPersona(
        settings: settings,
        mode: mode,
        life: life,
        device: device,
        location: settings.followLocation ? _whereText() : '',
        extras: extras,
        battery: battery == null ? '' : '${battery!.level}%${battery!.charging ? ', charging' : ''}',
        outfit: outfitText(sceneNow),
        lastTalked: _lastTalked(),
        recentLines: _recentYura(),
        // Only the parts of her instructions this talk needs (smaller = more free answers a day).
        topics: [
          text,
          ...chat.where((c) => c.role == 'hiro').toList().reversed.take(4).map((c) => c.text),
          mode,
          if (activity.on) activity.kind,
          if (extras.tracker.session != null) 'focus',
          if (news.isNotEmpty) 'news',
        ].join(' '),
        note: (herDay.isEmpty ? '' : 'YOUR OWN DAY (your life in the phone; mention only if it fits): today you ${herDay.join('; then you ')}. ') +
            (screen.isEmpty ? '' : '$screen\n') +
            (inbox.isEmpty ? '' : '$inbox\n') +
            (draft != null && draft!.fresh ? 'A message is waiting for his yes: ${draft!.confirm} (if he changes it, write it again with message send). ' : '') +
            (seen != null
                ? 'CAMERA MODE: Hiro is showing you what his phone camera sees right now (the attached picture). You are out with him, standing next to him there. '
                      'Answer about what you see when it fits his message (name things, read signs for him, react like a friend), in 1-2 short sentences. Never describe people in a hurtful way. '
                      'If he asks in any way to close, stop, exit or turn off the camera, add [[camera do=close]] (only saying it does nothing). '
                      '${cameraPlaces.isEmpty ? '' : '\n$cameraPlaces\n'}'
                : '') +
            (_fromVoice
                ? 'He is talking to you out loud, so answer fast and short: 1-2 short sentences, unless he asks for more detail or a list. '
                : '') +
            (_fromVoice && audio == null
                ? '(Hiro SAID this out loud; the phone\'s speech recognition wrote it down and may have misheard some words. Work out what he meant.) '
                : '') +
            (audio != null
                ? 'Hiro sent a VOICE message (the attached audio). Start your reply with one line: [[heard: exactly what he said, in his own words and language]], then the control line as usual. '
                      'He speaks English with a Bhutanese accent and mixes in Dzongkha; he calls you "Yura" (it can sound like "Eura", "Yura", "Ura" or "Euro": it is always your name). '
                      'Words he often uses: Yura, Hiro, Boss, kuzuzangpo, kadrinchey, la, Thimphu, Paro, ema datshi, Dzongkha${extras.words.isEmpty ? '' : ', ${extras.words.take(30).map((w) => w.dz).join(', ')}'}. '
                      '${inBackground ? 'He is in another app (${_appKind == 'video' || _appKind == 'social' ? 'watching videos/reels' : 'busy'}); keep the reply very short. ' : ''}'
                      'If you could not make out his words, write [[heard: ?]] and kindly ask him to say it again.${_justWoke ? ' Also: you were asleep and he just woke you up, so be sleepy and a little grumpy-cute.' : ''}'
                : _justWoke
                ? 'You were asleep in bed and Hiro just woke you up. You are sitting up in bed in your white pajamas with little blue flowers, rubbing one eye. Be sleepy and a little grumpy-cute this time (a yawn, "mmh… Hiro?"), then help him.'
                : pajamas
                ? "It's late; you're awake in your pajamas because Hiro woke you. Be a bit sleepy and soft."
                : ''),
        scene: SceneInfo(place: place, time: time, season: season, visitable: visitable, weather: weather),
      );
      final system = news.isEmpty ? persona : (stable: persona.stable, context: '${persona.context}\n\n$news\nUse these headlines for news (say where they are from if useful). Only search the web if he asks for more detail.');
      final history = chat.where((c) => c.role != 'note' && !c.error).toList();
      final turns = history.skip(max(0, history.length - 12)).map((c) => (role: c.role, text: c.text)).toList();
      String raw;
      // Her real voice starts on the first sentence while the rest is still being written.
      final chunker = _canStreamVoice && audio == null && seen == null ? SpeechChunker() : null;
      SpeechFeed? feed;
      Future<void>? early;
      void stopEarly() {
        if (feed == null) return;
        _sayToken++;
        _saying = false;
        feed!.finish();
        feed = null;
        _liveFeed = null;
      }
      // Actions happen the moment they appear in her reply (the app opens while
      // she's still talking), not after the whole reply is in.
      final ranEarly = <String>[];
      final earlyNotes = <Future<List<abilities_note.Note>>>[];
      void runEarly(String soFar) {
        for (final a in parseReply(soFar).actions) {
          final k = '${a.id}=${a.value}';
          // (Messages wait: she reads them out first. Locked phone: unlock first.)
          if (ranEarly.contains(k) || a.id.startsWith('message ') || (overLock && _needsUnlock(a.id))) continue;
          ranEarly.add(k);
          earlyNotes.add(runAbilities([a], this).then((notes) {
            final open = notes.where((n) => n.url != null && !n.soft).firstOrNull;
            if (open != null) unawaited(launcher.openUrl(open.url!));
            return notes;
          }));
        }
      }

      try {
        final model = settings.model;
        raw = await think(
          settings: settings,
          system: system,
          history: turns,
          audio: audio,
          image: seen,
          onText: (soFar) {
                  if (soFar.contains(']]')) runEarly(soFar);
                  if (chunker == null) return;
                  final got = chunker.feed(soFar);
                  if (got.isEmpty || (feed != null && feed!.done)) return;
                  if (feed == null) {
                    feed = _liveFeed = SpeechFeed(got);
                    early = _speak(feed!, chunker.mood ?? 'neutral');
                  } else {
                    feed!.add(got);
                    _showCaption(feed!.text);
                  }
                },
        );
        if (settings.model != model) unawaited(saveSettings()); // she switched to a newer model
        offline = false;
      } on BrainError catch (e) {
        stopEarly();
        if (e.kind == 'offline') {
          // No internet: her small offline helper handles simple things.
          offline = true;
          raw = offlineReply(text, system.context);
        } else {
          // Brain busy or out of free messages: simple commands still work.
          final quick = const ['busy', 'quota', 'empty', 'model'].contains(e.kind) ? helperReply(text, system.context, offline: false) : null;
          if (quick == null) rethrow;
          raw = quick;
        }
      }
      final reply = parseReply(raw);
      if (audio != null) {
        // Show what she heard in the chat (and use it for the rest of this reply).
        final heard = (reply.heard ?? '').trim();
        mine.text = heard.isEmpty || heard == '?' ? "🎤 (she couldn't catch that)" : heard;
        _heard(heard.isEmpty || heard == '?' ? '🎤 (couldn\'t catch that)' : heard);
        text = mine.text;
        _saveChat();
      }
      if (reply.mode != null && reply.mode != mode) setMode(reply.mode!);
      if (reply.place != null && reply.place != place) setPlace(reply.place!, hold: true);
      // Safety net: Hiro said "open X" but her reply forgot the action line.
      final askedApp = openRequest(text);
      if (askedApp != null && !reply.actions.any((a) => a.id.startsWith('open '))) {
        reply.actions.add((id: 'open app', value: askedApp));
      }
      final searched = List.of(lastSources);
      // Over the lock screen: apps, messages and copying wait for his unlock.
      if (overLock && reply.actions.any((a) => _needsUnlock(a.id)) && !await unlockPhone()) {
        reply.actions.removeWhere((a) => _needsUnlock(a.id));
        reply.text = '${reply.text.trim()} Unlock your phone first, then ask me again.';
      }
      _draftSay = null;
      // The ones not done yet (most were done while her reply came in).
      final rest = List.of(reply.actions);
      for (final k in ranEarly) {
        final i = rest.indexWhere((a) => '${a.id}=${a.value}' == k);
        if (i >= 0) rest.removeAt(i);
      }
      final lateNotes = await runAbilities(rest, this);
      final notes = [for (final f in earlyNotes) ...await f, ...lateNotes];
      // A message waiting for his yes: she reads out exactly what will be sent.
      if (_draftSay != null) reply.text = '${reply.text.trim()} $_draftSay'.trim();
      chat.add(ChatItem('yura', reply.text));
      for (final n in notes) {
        chat.add(ChatItem('note', n.text, url: n.url, button: n.buttonLabel, soft: n.soft));
      }
      if (searched.isNotEmpty) {
        // She looked it up on Google: show where it came from.
        setActivity('news', length: const Duration(minutes: 3));
        final names = searched.map((x) => x.title).toSet().take(4).join(' · ');
        chat.add(ChatItem('note', '🔎 From Google: $names', url: searched.first.url, button: 'Open source', soft: true));
      }
      final reelOnly = reply.actions.isNotEmpty && reply.actions.every((a) => a.id == 'reel do');
      _saveChat();
      busy = false;
      notifyListeners();
      // Open the first thing she was asked to open (a button stays in the chat too).
      final toOpen = lateNotes.where((n) => n.url != null && !n.soft).firstOrNull;
      if (toOpen != null) unawaited(launcher.openUrl(toOpen.url!));
      if (reply.mood == 'happy' || reply.mood == 'laugh') _smile(reply.mood == 'laugh' ? 2200 : 1400);
      if (reelOnly) {
        stopEarly();
        // Reels: tiny Yura just does it, with a little bubble. No talking over his video.
        if (reply.text.trim().isNotEmpty) unawaited(mini.say(reply.text.trim()));
        _justWoke = false;
        return;
      }
      // Without her voice, tiny Yura shows the words; with it, they show as she says them.
      if (inBackground && (!settings.voiceout || mode == 'dnd')) unawaited(mini.say(speakable(reply.text).length > 90 ? '${speakable(reply.text).substring(0, 88)}…' : speakable(reply.text)));
      final Future<void> speech;
      if (feed != null && early != null) {
        // She's already talking: hand her the rest of the reply.
        feed!.add(chunker!.finish(reply.text));
        feed!.finish();
        _liveFeed = null;
        speech = early!;
      } else {
        stopEarly();
        speech = say(reply.text, mood: reply.mood);
      }
      if (sleepWords.hasMatch(text)) {
        // She says goodnight, then falls asleep (even if the voice gets stuck).
        unawaited(speech.timeout(const Duration(seconds: 20), onTimeout: () {}).then((_) => Future.delayed(const Duration(seconds: 2), goToSleep)));
      }
      await speech;
      // Hands-free: after she answers a spoken message, she listens again by herself,
      // until Hiro goes quiet or says goodbye.
      final bye = RegExp(r"^(bye|goodbye|stop|that'?s all|thanks?,? yura|thank you,? yura|good ?night)\b|\brest now\b", caseSensitive: false).hasMatch(text);
      _justWoke = false;
      final waitingYes = _fromVoice && draft != null && draft!.fresh && mode != 'dnd';
      if (waitingYes || (_fromVoice && settings.handsFree && !bye && toOpen == null && mode != 'dnd' && !inBackground)) {
        await Future.delayed(const Duration(milliseconds: 350));
        unawaited(talk(continuing: true));
      }
    } on BrainError catch (e) {
      busy = false;
      _endLiveFeed();
      final msg = _errors[e.kind] ?? _errors['other']!;
      chat.add(ChatItem('yura', msg, error: true));
      // The exact reason, small, so Hiro can screenshot it for fixing.
      chat.add(
        ChatItem(
          'note',
          'Details: ${e.kind}${e.message.isNotEmpty ? ' · ${e.message.length > 300 ? e.message.substring(0, 300) : e.message}' : ''}',
          soft: true,
        ),
      );
      notifyListeners();
      await say(msg, mood: 'gentle');
    } catch (e) {
      busy = false;
      _endLiveFeed();
      chat.add(ChatItem('yura', _errors['other']!, error: true));
      final d = '$e';
      chat.add(ChatItem('note', 'Details: ${d.length > 300 ? d.substring(0, 300) : d}', soft: true));
      debugPrint('Yura error: $e');
      notifyListeners();
    }
  }

  void _smile(int ms) {
    happy = true;
    notifyListeners();
    Future.delayed(Duration(milliseconds: ms), () {
      happy = false;
      notifyListeners();
    });
  }

  /// Speak a reply. Long answers: say the start; the rest is in the chat.
  final realVoice = RealVoice();
  final groqVoice = GroqVoice();
  int _sayToken = 0;
  bool _toldVoiceRest = false;

  /// For Settings: is her natural voice free to use right now?
  String voiceStatus() {
    final g = settings.groqKey.isEmpty ? null : groqVoice.restUntil, r = settings.key.isEmpty ? null : realVoice.restUntil;
    String at(DateTime t) => DateFormat('h:mm a').format(t);
    final parts = [
      if (settings.groqKey.isNotEmpty) 'Groq voice ${g == null ? 'ready ✓' : 'resting until ${at(g)}'}',
      if (settings.key.isNotEmpty) 'Google voice ${r == null ? 'ready ✓' : 'resting until ${at(r)}'}',
    ];
    return parts.isEmpty ? 'no key yet' : parts.join(' · ');
  }

  /// When her natural voice is back ("back at 2:05 pm"), or ''.
  String voiceBackText() {
    final times = [if (settings.groqKey.isNotEmpty) groqVoice.restUntil, if (settings.key.isNotEmpty) realVoice.restUntil].whereType<DateTime>().toList()..sort();
    if (times.isEmpty) return '';
    final at = times.first;
    final mins = at.difference(DateTime.now()).inMinutes;
    return mins < 2 ? 'It should be back in a minute.' : 'It should be back ${mins < 60 ? 'in about $mins minutes' : 'around ${DateFormat('h:mm a').format(at)}'}.';
  }
  /// Short lines in her natural voice, kept so they cost no free voice limit next time.
  final _voiceCache = VoiceCache(() async => Directory('${(await getApplicationSupportDirectory()).path}/voice_cache'));

  bool _saying = false; // between her sentences she's still "talking"
  SpeechFeed? _liveFeed; // her voice while the reply is still being written

  void _endLiveFeed() {
    final f = _liveFeed;
    if (f == null) return;
    _liveFeed = null;
    _sayToken++;
    _saying = false;
    f.finish();
  }

  Future<void> say(String text, {String mood = 'neutral'}) async {
    if (mode == 'dnd') return;
    var spoken = speakable(text);
    if (spoken.isEmpty) return;
    if (!settings.voiceout) {
      _showCaption(spoken, hideAfter: Duration(milliseconds: min(9000, 2500 + spoken.length * 45)));
      return;
    }
    if (spoken.length > 420) {
      final first = RegExp(r'[^.!?]+[.!?]+').allMatches(spoken).take(2).map((m) => m.group(0)).join(' ');
      spoken = '${first.isEmpty ? spoken.substring(0, 300) : first} The rest is in the chat, Hiro.';
    }
    await _speak(SpeechFeed(splitForSpeech(spoken), true), mood);
  }

  /// Her real voice can stream: she talks while the rest of the reply is still coming.
  bool get _canStreamVoice =>
      settings.voiceout && settings.realVoice && mode != 'dnd' && !inBackground && (settings.key.isNotEmpty || settings.groqKey.isNotEmpty);

  /// Say the pieces in [feed], one after another; more may arrive while she talks.
  Future<void> _speak(SpeechFeed feed, String mood) async {
    _sayAt = DateTime.now();
    final my = ++_sayToken;
    _saying = true;
    _talkMood = mood;
    notifyListeners();
    try {
      if (settings.realVoice && (settings.key.isNotEmpty || settings.groqKey.isNotEmpty)) {
        // Piece by piece: she starts talking as soon as the first one is
        // ready, and the next one is made while she says the one before.
        final model = settings.ttsModel;
        // Groq's natural voice first (it answers in about a second), Google's
        // when it rests (slower, a few seconds), the phone voice last.
        // Singing: Google's voice first (it can carry a tune).
        final who = '${settings.groqVoice}/${settings.realVoiceName}';
        Future<Uint8List?> make(int i) async {
          final text = pronounce(feed.parts[i]);
          final kept = await _voiceCache.get(who, mood, text);
          if (kept != null) return kept;
          final wav = mood == 'sing'
              ? await realVoice.make(settings, text, mood) ?? await groqVoice.make(settings, text, mood)
              : await groqVoice.make(settings, text, mood) ?? await realVoice.make(settings, text, mood);
          if (wav != null) {
            unawaited(_voiceCache.put(who, mood, text, wav));
            if (_toldVoiceRest) {
              // Her free voice limit refilled: tell him once.
              _toldVoiceRest = false;
              chat.add(ChatItem('note', 'My natural voice is back 💙 (the free limit refilled).', soft: true));
            }
          }
          return wav;
        }
        var i = 0;
        Future<Uint8List?>? next = make(0);
        while (true) {
          final wav = await next!;
          if (my != _sayToken) return; // stopped or replaced
          if (wav == null) break;
          next = i + 1 < feed.parts.length ? make(i + 1) : null;
          _sayingNow(feed.parts[i], wav); // her words show as she says them
          if (!await voice.playWav(wav)) break;
          if (my != _sayToken) return;
          i++;
          if (next == null) {
            while (i >= feed.parts.length && !feed.done) {
              await feed.more;
              if (my != _sayToken) return;
            }
            if (i >= feed.parts.length) break;
            next = make(i);
          }
        }
        if (settings.ttsModel != model) unawaited(saveSettings());
        if (i >= feed.parts.length) {
          _showCaption(feed.parts.last, hideAfter: const Duration(milliseconds: 1500));
          return;
        }
        if ((realVoice.resting || settings.key.isEmpty) && (groqVoice.resting || settings.groqKey.isEmpty) && !_toldVoiceRest) {
          _toldVoiceRest = true;
          final g = groqVoice.lastProblem.toLowerCase();
          chat.add(g.contains('terms')
              ? ChatItem('note', "My Groq voice needs one tap from you first: open the Groq page below, sign in and accept the voice's terms. Using the phone voice for now.",
                  url: 'https://console.groq.com/playground?model=canopylabs%2Forpheus-v1-english', button: 'Accept Groq voice terms ↗', soft: true)
              : ChatItem('note', 'My natural voices are resting (free limit used up). Using the phone voice for now. ${voiceBackText()} I\'ll tell you when it\'s back.', soft: true));
          notifyListeners();
        }
        // The phone voice says what's left (once the whole reply is in).
        while (!feed.done) {
          await feed.more;
          if (my != _sayToken) return;
        }
        feed.parts.removeRange(0, i);
      }
      final spoken = feed.text;
      _sayingNow(spoken, null);
      await voice.speak(spoken, voice: settings.voice, rate: settings.rate, pitch: settings.pitch, mood: mood);
      _showCaption(spoken, hideAfter: const Duration(milliseconds: 2500));
    } finally {
      if (my == _sayToken) {
        _saying = false;
        _saidEndAt = DateTime.now();
        _talkMood = '';
        speaking = false;
        notifyListeners();
      }
    }
  }

  /// What she's saying right now: on screen (and on tiny Yura's bubble when
  /// he's in another app) for as long as this piece of her voice lasts.
  void _sayingNow(String text, Uint8List? wav) {
    var ms = 1200 + text.length * 70;
    if (wav != null && wav.length > 44) {
      final byteRate = ByteData.sublistView(wav, 28, 32).getUint32(0, Endian.little);
      if (byteRate > 0) ms = (wav.length - 44) * 1000 ~/ byteRate + 500;
    }
    _showCaption(text);
    if (inBackground) unawaited(mini.say(text.length > 120 ? '${text.substring(0, 118)}…' : text, ms: ms));
  }

  void _showCaption(String text, {Duration? hideAfter}) {
    _captionTimer?.cancel();
    if (!settings.wordsOnScreen) return; // her words go to the Chat, not on her
    caption = text;
    captionOn = true;
    notifyListeners();
    if (hideAfter != null) {
      _captionTimer = Timer(hideAfter, () {
        captionOn = false;
        notifyListeners();
      });
    }
  }

  Future<void> stopAll() async {
    _taskStop = true; // a task in his apps stops at its next step
    _sayToken++;
    _saying = false;
    await voice.stop();
    await voice.stopListening();
    captionOn = false;
    notifyListeners();
  }

  /// Tap Yura / mic / Space: listen, then send what was heard.
  /// `continuing`: she's listening again by herself in a hands-free conversation.
  Future<void> talk({bool continuing = false, bool chime = false, bool again = false}) async {
    touch();
    wake();
    if (listening) {
      ear.finish();
      await voice.stopListening();
      return;
    }
    _sayToken++;
    _saying = false;
    // Her listening pose at once (the microphone is handed over just after).
    captionOn = false;
    listening = true;
    partial = '';
    heardText = '';
    missedAt = 0;
    notifyListeners();
    if (inBackground) unawaited(mini.say('👂'));
    unawaited(phone.duck(true)); // other apps' music and reels pause while she listens
    unawaited(songPlayer.hold(true)); // her music pauses too, so she hears him clearly
    await voice.stop();
    await wakeWords.pause(); // free the microphone
    // "Hey Yura": a soft ding, so Hiro knows she's listening now.
    if (chime) await _ding();
    String? problem;
    void onPartial(String t) {
      partial = t;
      notifyListeners();
    }

    // Clear hearing: her Gemini brain listens to the recording itself
    // (with the phone's noise remover on). Needs internet and the Gemini key.
    if (isAndroid && settings.clearHearing && (settings.groqKey.isNotEmpty || (settings.key.isNotEmpty && !geminiOut)) && !offline) {
      var noisy = false;
      Future<String?>? early; // his words, written down while she waits to be sure he's done
      final audio = await ear.listen(
        onPause: settings.groqKey.isEmpty ? null : (wav) => early = groqHear(settings, wav, hints: _hearHints),
        onLevel: (l) {
          hearLevel = l;
          partial = noisy ? "🌬️ It's loud here: hold me close, tap me when you're done" : '🎤 ${'●' * (1 + (l * 5).round())}';
          notifyListeners();
        },
        onNoisy: () {
          noisy = true;
          // On tiny Yura too, but only now and then (not every time in a noisy place).
          if (inBackground && DateTime.now().difference(_noisyTold) > const Duration(minutes: 10)) {
            _noisyTold = DateTime.now();
            unawaited(mini.say("🌬️ Loud here! Hold me close, tap me when you're done"));
          }
        },
      );
      hearLevel = 0;
      unawaited(phone.duck(false));
      unawaited(songPlayer.hold(false));
      unawaited(wakeWords.resume());
      listening = false;
      partial = '';
      notifyListeners();
      // Only his voice: always, however she was called (his name, a tap on
      // her or tiny Yura, the mic button): someone else is turned away.
      if (audio != null && _voiceLock) {
        final v = await voiceId.check(audio, wav: true, clearDb: ear.lastClearDb);
        if (v == VoiceVerdict.stranger) {
          notifyListeners();
          await _turnAway();
          return;
        }
        // Not sure, but only a small thing (next reel, pause, volume): done.
        String? small;
        if (v == VoiceVerdict.unsure && settings.groqKey.isNotEmpty) {
          final said = await ((ear.spokeSincePause ? null : early) ?? groqHear(settings, audio, hints: _hearHints));
          if (said != null && harmlessCommand(said)) small = said;
        }
        if (small != null) {
          _heard(small);
          await send(small, fromVoice: true);
          return;
        }
        if (v != VoiceVerdict.him) {
          notifyListeners();
          if (!again && v == VoiceVerdict.unsure) return _notSure();
          // Still can't tell (or her voice checker isn't working): nothing is done.
          final why = voiceId.problem.isNotEmpty
              ? "🔒 My voice checker isn't working, so I can't take voice orders. Type to me for now."
              : _own('still_not_sure', "🔒 Sorry, I still couldn't tell it was you, so I did nothing. Try somewhere quieter, or type to me.");
          if (inBackground) unawaited(mini.say(why));
          _showCaption(why, hideAfter: const Duration(seconds: 4));
          return;
        }
      }
      if (audio != null) {
        _heard('🎤 …');
        await send('', fromVoice: true, audio: audio, early: ear.spokeSincePause ? null : early);
      } else if (!continuing) {
        _addNote("I didn't hear anything. Tap me and talk a bit closer? 💜");
        await _missed();
      }
      return;
    }
    // Only his voice, but no internet: the phone's own ears give her no
    // recording to check, so she doesn't take orders by voice now.
    if (_voiceLock) {
      listening = false;
      partial = '';
      unawaited(wakeWords.resume());
      unawaited(phone.duck(false));
      unawaited(songPlayer.hold(false));
      notifyListeners();
      _showCaption("🔒 No internet: I can't check it's you. Type to me for now.", hideAfter: const Duration(seconds: 4));
      return;
    }
    var heard = await voice.listen(lang: settings.listen, onPartial: onPartial, onError: (e) => problem = e);
    unawaited(phone.duck(false));
    unawaited(songPlayer.hold(false));
    unawaited(wakeWords.resume());
    if (heard.trim().isEmpty && (problem ?? '').contains('network')) {
      // No internet: try the phone's offline speech recognition once.
      problem = null;
      heard = await voice.listen(lang: settings.listen, onDevice: true, onPartial: onPartial, onError: (e) => problem = e);
      if (heard.trim().isEmpty && problem != null) {
        _addNote(
          "I'm offline and this phone has no offline speech pack yet, so type to me for now. (Settings → Google → Voice → Offline speech recognition → download English.)",
        );
        listening = false;
        notifyListeners();
        return;
      }
    }
    listening = false;
    partial = '';
    notifyListeners();
    if (heard.trim().isNotEmpty) {
      _heard(heard);
      await send(heard, fromVoice: true);
    } else if (continuing) {
      return; // Hiro went quiet: the conversation ends softly.
    } else if (problem != null && problem != 'error_no_match' && problem != 'error_speech_timeout') {
      _addNote(
        problem == 'unavailable'
            ? "I can't hear on this device. Check that the microphone is allowed for Yura, or just type to me. 💜"
            : "I couldn't hear that. Try again?",
      );
    } else if (!continuing) {
      await _missed();
    }
  }

  DateTime _noisyTold = DateTime(2000);

  Uint8List? _dingWav;
  Future<void> _ding() async {
    try {
      _dingWav ??= (await rootBundle.load('assets/yura/ding.wav')).buffer.asUint8List();
      await voice.playWav(_dingWav!);
    } catch (_) {}
  }

  Uint8List? _gotWav;

  /// A soft falling "got it" sound: your voice reached her.
  /// The little "got it" chime (when she can't know his words yet).
  Future<void> _gotIt() async {
    try {
      _gotWav ??= (await rootBundle.load('assets/yura/gotit.wav')).buffer.asUint8List();
      await voice.playWav(_gotWav!);
    } catch (_) {}
  }

  /// Her tiny first reaction to what he said ("Hmm…" to a question, "Aww…" when
  /// he's tired), in her own voice. Saved on the phone, so it plays at once.
  /// She keeps up to 6 of her own recorded sounds for each kind, never plays
  /// the same one twice in a row, and swaps the oldest for a new one each day
  /// (her voice service has a small free daily limit, kept for her answers).
  Future<void> _react(String said) async {
    final kind = reactionKind(said);
    if (kind == null || _rand.nextInt(4) == 0) return; // sometimes she just answers
    try {
      final mine = await _sounds(kind);
      unawaited(_stockReactions(kind));
      if (mine.isEmpty) return;
      final last = _lastSound[kind] ?? const <String>[];
      final fresh = mine.where((f) => !last.contains(f.path)).toList();
      final pick = (fresh.isNotEmpty ? fresh : mine)[_rand.nextInt(fresh.isNotEmpty ? fresh.length : mine.length)];
      _lastSound[kind] = [...last, pick.path].skip(max(0, last.length + 1 - (mine.length > 3 ? 3 : mine.length - 1))).toList();
      await voice.playWav(await pick.readAsBytes());
    } catch (_) {}
  }

  final Map<String, List<String>> _lastSound = {};

  Future<Directory?> _reactDir() async {
    if (kIsWeb || !settings.voiceout || !settings.realVoice || settings.groqKey.isEmpty) return null;
    final base = (await getApplicationSupportDirectory()).path;
    final old = Directory('$base/reactions'); // the old fixed sounds
    if (await old.exists()) unawaited(old.delete(recursive: true).then((_) {}, onError: (_) {}));
    return Directory('$base/own_sounds')..createSync(recursive: true);
  }

  /// Her recorded sounds for [kind] in her current voice, oldest first.
  Future<List<File>> _sounds(String kind) async {
    final dir = await _reactDir();
    if (dir == null) return [];
    final v = settings.groqVoice;
    return dir.listSync().whereType<File>().where((f) => f.path.split('/').last.startsWith('${v}_${kind}_')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
  }

  final Set<String> _stocking = {};
  final Map<String, String> _soundDay = {};

  /// Records new sounds for [kind]: up to 6, then one fresh one a day.
  Future<void> _stockReactions(String kind) async {
    if (_stocking.contains(kind)) return;
    _stocking.add(kind);
    try {
      final dir = await _reactDir();
      if (dir == null) return;
      final v = settings.groqVoice;
      final today = dayKey(DateTime.now());
      for (var n = 0; n < 6; n++) {
        final have = await _sounds(kind);
        if (have.length >= 6) {
          if (_soundDay[kind] == today) return;
          final made = DateTime.fromMicrosecondsSinceEpoch(int.tryParse(have.first.path.split('_').last.split('.').first) ?? 0);
          if (DateTime.now().difference(made).inHours < 20) return;
        }
        final text = own.take(kind);
        if (text == null) return; // she's still writing them
        final wav = await groqVoice.make(settings, text, kind == 'soft' ? 'gentle' : 'neutral', voice: v, trial: true);
        if (wav == null) return;
        await File('${dir.path}/${v}_${kind}_${DateTime.now().microsecondsSinceEpoch}.wav').writeAsBytes(wav);
        if (have.length >= 6) {
          await have.first.delete(); // the oldest makes room for the new one
          _soundDay[kind] = today;
          return;
        }
      }
    } catch (_) {
    } finally {
      _stocking.remove(kind);
    }
  }

  static const _ownPkg = 'com.hiro.yura';
  final List<String> _appTrail = [];

  String _openedPkg = '';
  DateTime _openedAt = DateTime(2000);

  /// She just opened [pkg]: it's in front now (before the app check catches up).
  void _opened(String pkg) {
    _openedPkg = pkg;
    _openedAt = DateTime.now();
    _appTrail
      ..remove(pkg)
      ..insert(0, pkg);
    if (_appTrail.length > 8) _appTrail.removeLast();
  }

  /// The app in front right now ('' when it's Yura herself).
  String get _frontApp {
    if (DateTime.now().difference(_openedAt).inSeconds < 4) return _openedPkg;
    return inBackground && _app.isNotEmpty && !const ['home'].contains(_appKind) ? _app : '';
  }

  /// Closes [pkg] quietly in the background, unless it's Yura, the home screen or playing music.
  Future<bool> _closeQuietly(String pkg) async {
    if (pkg.isEmpty || pkg == _ownPkg || pkg == (_homeApp ?? '')) return false;
    if ((await phone.playingApps()).contains(pkg)) return false;
    return phone.closeApp(pkg);
  }

  /// The installed app he clearly named ("insta" → Instagram), or null.
  Future<({String name, String packageName})?> _realApp(String name) async {
    final app = await launcher.findApp(name);
    String norm(String x) => x.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    const short = {'insta': 'instagram', 'ig': 'instagram', 'fb': 'facebook', 'yt': 'youtube', 'wa': 'whatsapp', 'tg': 'telegram', 'messenger': 'messenger'};
    final want = norm(short[norm(name)] ?? name);
    if (app == null || want.isEmpty || !(norm(app.name).contains(want) || want.contains(norm(app.name)))) return null;
    return (name: app.name, packageName: app.packageName);
  }

  /// "Open Insta and open Reels": opens the app, then (once it's up) presses
  /// the button. Null when the first part isn't an app on his phone.
  Future<String?> _openThenTap(String t) async {
    if (!isAndroid || cameraOn) return null;
    final whole = appCommand(t);
    if (whole?.kind == 'switch' && await _realApp(whole!.name) != null) return null; // "open YouTube Music" is one app
    for (final c in appThenButton(t)) {
      final app = await _realApp(c.app);
      if (app == null) continue;
      final opened = await _appAsk('switch', c.app);
      if (opened == null || opened.startsWith('Unlock')) return opened; // couldn't open (locked phone)
      if (!await phone.touchReady()) {
        return '$opened. To press “${c.button}” for you I need my touch helper: turn it on in Settings → 🔒 Privacy & permissions.';
      }
      unawaited(() async {
        // Old phones take a while to open an app: wait until it's in front.
        for (var i = 0; i < 16 && await phone.screenApp() != app.packageName; i++) {
          await Future.delayed(const Duration(milliseconds: 500));
        }
        await Future.delayed(const Duration(milliseconds: 600));
        final r = await screenDo('tap ${c.button}');
        if (r.isNotEmpty) {
          chat.add(ChatItem('note', r));
          notifyListeners();
          if (inBackground) unawaited(mini.say(r));
        }
      }());
      return '$opened, then ${c.button} 👆';
    }
    return null;
  }

  Future<String?> _appAsk(String kind, String name) async {
    const needTouch = 'I need my touch helper for that: turn on "Yura touch helper" in Settings → 🔒 Privacy & permissions.';
    if (overLock && const ['switch', 'last', 'recents'].contains(kind) && !await unlockPhone()) return 'Unlock your phone first, then I can do that.';
    switch (kind) {
      case 'switch':
        final app = await launcher.findApp(name);
        // Only a clear app name (not just a word hidden in some package name).
        String norm(String x) => x.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        const short = {'insta': 'instagram', 'ig': 'instagram', 'fb': 'facebook', 'yt': 'youtube', 'wa': 'whatsapp', 'tg': 'telegram', 'messenger': 'messenger'};
        final want = norm(short[norm(name)] ?? name);
        if (app == null || want.isEmpty || !(norm(app.name).contains(want) || want.contains(norm(app.name)))) return null; // not an app: her brain takes it
        final before = _frontApp;
        if (!await launcher.openPackage(app.packageName)) return null;
        _opened(app.packageName);
        chat.add(ChatItem('note', '📲 Opened ${app.name}'));
        if (before.isNotEmpty && before != app.packageName) {
          // Close the app he left, once the new one is in front.
          Future.delayed(const Duration(milliseconds: 1500), () => _closeQuietly(before));
        }
        return _own('open_app', 'Opening ${app.name}', x: app.name);
      case 'last':
        final front = _frontApp;
        var trail = _appTrail.where((p) => p != front).toList();
        if (trail.isEmpty) {
          final home = _homeApp ?? await phone.homeApp();
          trail = (await phone.recentApps()).where((p) => p != front && p != _ownPkg && p != home && appKind(p, home) != 'private').toList();
        }
        if (trail.isEmpty) return "I don't know which app you were in before.";
        final target = trail.first;
        final label = (await launcher.installedApps()).where((a) => a.packageName == target).firstOrNull?.name ?? 'your last app';
        if (!await launcher.openPackage(target)) return "Hmm, Android didn't let me open $label.";
        _opened(target);
        if (front.isNotEmpty) Future.delayed(const Duration(milliseconds: 1500), () => _closeQuietly(front));
        return _own('switch_back', 'Back to $label', x: label);
      case 'close':
        String pkg, label;
        if (name.isEmpty) {
          pkg = _frontApp;
          if (pkg.isEmpty) return null; // he's in Yura: "close it" means something else
          label = (await launcher.installedApps()).where((a) => a.packageName == pkg).firstOrNull?.name ?? 'that app';
        } else {
          final app = await launcher.findApp(name);
          if (app == null) return null;
          pkg = app.packageName;
          label = app.name;
        }
        if (pkg == _ownPkg) return null;
        if ((await phone.playingApps()).contains(pkg)) return "$label is playing something, so I'll leave it running.";
        if (pkg == _frontApp) {
          // It's in front: go to the home screen first, then close it.
          await phone.globalAction('home');
          await Future.delayed(const Duration(milliseconds: 700));
        }
        await _closeQuietly(pkg);
        _appTrail.remove(pkg);
        return _own('close_app', 'Closed $label', x: label);
      case 'closeAll':
        final home = _homeApp ?? await phone.homeApp();
        final playing = await phone.playingApps();
        final front = _frontApp;
        if (front.isNotEmpty && !playing.contains(front)) {
          await phone.globalAction('home');
          await Future.delayed(const Duration(milliseconds: 700));
        }
        var n = 0;
        for (final p in await phone.recentApps(hours: 12)) {
          if (p == _ownPkg || p == home || playing.contains(p)) continue;
          if (await phone.closeApp(p)) n++;
        }
        _appTrail.clear();
        if (n == 0) return 'Nothing was running in the background 👍';
        return _own('close_all', 'Closed $n apps', x: '$n');
      case 'recents':
        return await phone.globalAction('recents') ? '' : needTouch;
      case 'home':
        return await phone.globalAction('home') ? '' : needTouch;
      case 'back':
        // "Go back" with music on means the previous song.
        if (songPlayer.active || await phone.musicPlaying()) return null;
        return await phone.globalAction('back') ? '' : needTouch;
    }
    return null;
  }

  /// Her brain's [[app do=…]] (when he said it in a way the quick rules missed).
  @override
  Future<String> appDo(String what) async {
    final w = what.trim();
    final r = switch (w) {
      'back' || 'last' => await _appAsk('last', ''),
      'home' => await _appAsk('home', ''),
      'recents' => await _appAsk('recents', ''),
      'close all' => await _appAsk('closeAll', ''),
      'close this' || 'close it' => await _appAsk('close', ''),
      _ when w.startsWith('close ') => await _appAsk('close', w.substring(6).trim()),
      _ => null,
    };
    return r ?? '';
  }

  /// Her brain's [[camera do=…]] (when he said it in a way the quick rules missed).
  @override
  Future<String> cameraDo(String what) async {
    if (what == 'open' && cameraOn) return '';
    if (what != 'open' && !cameraOn) return '';
    return await _cameraAsk(what) ?? '';
  }

  Future<String?> _cameraAsk(String ask) async {
    switch (ask) {
      case 'open':
        if (overLock && !await unlockPhone()) return 'Unlock your phone first, then I can look with you.';
        openCamera.value++;
        return _own('camera_open', 'Okay, show me! 📷');
      case 'close':
        closeCamera.value++;
        return _own('camera_close', 'Camera off 💙');
      case 'comments on':
        setCameraComments(true);
        return _own('comments_on', 'Okay, I\'ll comment on what I see 👀');
      case 'comments off':
        setCameraComments(false);
        return _own('comments_off', 'Okay, quiet 🤐');
    }
    return null;
  }

  /// Her brain writes fresh lines for one quick moment, in her style.
  Future<List<String>> _writeOwn(String what, List<String> avoid, {bool sound = false}) async {
    final ask = sound
        ? 'Write 10 different tiny sounds or reactions (1 to 3 words) you would make out loud in this moment: $what '
              'It plays right before your real answer, so keep it tiny and natural. Mix soft sounds and short words; every one different. '
        : 'Write 10 different short lines you would say out loud in this moment: $what '
              'Each under 14 words, most much shorter. Every line different in words and in how it starts. About one in four can be a little '
              'tsundere (proud, a small jab); the rest warm, playful, curious or simply clear. Some can end with one fitting emoji. ';
    final raw = await think(
      settings: settings,
      system: (
        stable: 'You are Yura, Hiro\'s anime AI friend who lives in his phone in Bhutan: a cute tsundere (proud, a bit sharp, easily flustered, '
            'secretly caring). Everything you write is spoken by your voice, so no *actions*, no quotes, no hashtags.',
        context: '',
      ),
      history: [
        (
          role: 'hiro',
          text: '$ask${avoid.isEmpty ? '' : 'Do NOT reuse or closely copy any of these, you already said them: ${avoid.join(' | ')}. '}'
              'Answer with only the lines, one per line, nothing else.',
        ),
      ],
    );
    return parseOwnLines(raw, sound: sound);
  }

  /// Her own words for a quick moment; [plain] only until she has written some.
  String _own(String key, String plain, {String x = ''}) => own.take(key, x: x) ?? plain;

  /// She heard Hiro: show it, and a sound so he knows.
  void _heard(String text) {
    heardText = text.trim();
    heardAt = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    if (inBackground && heardText.isNotEmpty) unawaited(mini.say('✓'));
  }

  /// She listened but heard nothing: say so out loud (not just in the chat).
  Future<void> _missed() async {
    missedAt = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 3600), notifyListeners); // back to what she was doing
    final line = _own('missed', "Hm? I didn't catch that. Say my name and try again?");
    if (inBackground) {
      unawaited(mini.say('🙉'));
    } else {
      await say(line, mood: 'gentle');
    }
  }

  /* ---------- watchdog: she never stays deaf ---------- */
  DateTime _sayAt = DateTime(2000);
  DateTime _saidEndAt = DateTime(2000); // when she last finished talking
  DateTime? _busySince;

  /// Every 15 s: anything stuck that would stop her hearing "Hey Yura" is put right.
  void _watchdog() {
    final now = DateTime.now();
    // "Busy" (thinking) for over 90 s: something went wrong; let her listen again.
    if (busy && !listening) {
      _busySince ??= now;
      if (now.difference(_busySince!) > const Duration(seconds: 90)) {
        busy = false;
        _busySince = null;
        notifyListeners();
      }
    } else {
      _busySince = null;
    }
    // "Talking" long after her last words (no answer is that long).
    if ((_saying || speaking) && _liveFeed == null && now.difference(_sayAt) > const Duration(minutes: 2)) {
      _saying = false;
      speaking = false;
      notifyListeners();
    }
    if (!settings.wakeWord || listening || busy || _saying || speaking) return;
    // Her ears were paused for listening and never given back.
    if (wakeWords.paused && now.difference(wakeWords.pausedAt) > const Duration(seconds: 20)) unawaited(wakeWords.resume());
    // The mic stopped sending sound (another app took it, or the phone stopped it): open it again.
    unawaited(wakeWords.heal());
  }

  /* ---------- lock-screen Yura ---------- */
  /// She's showing while the phone is locked: only her, no chats or settings.
  bool overLock = false;
  Timer? _lockTimer;
  DateTime _lockActive = DateTime(2000);

  static bool _needsUnlock(String id) => id.startsWith('open ') || id.startsWith('message ') || id == 'copy text' || id == 'phone settings';

  /// "Hey Yura" with the phone locked (and Lock-screen Yura on): the screen
  /// lights up and she shows over the lock screen.
  Future<void> _overLockIfLocked() async {
    if (!isAndroid || !settings.lockYura || !inBackground || !await phone.isLocked()) return;
    overLock = true;
    _lockActive = DateTime.now();
    notifyListeners();
    await phone.showOverLock();
    _watchLock();
    await Future.delayed(const Duration(milliseconds: 700)); // the screen comes on
  }

  void _watchLock() {
    _lockTimer?.cancel();
    _lockTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!overLock) return _lockTimer?.cancel();
      if (!await phone.isLocked()) {
        // He unlocked: the whole app again.
        overLock = false;
        _lockTimer?.cancel();
        notifyListeners();
        return;
      }
      if (listening || busy || speaking || _saying || inBackground) {
        _lockActive = DateTime.now();
        return;
      }
      if (DateTime.now().difference(_lockActive).inSeconds >= 12) await leaveLock(); // done talking: back to the lock screen
    });
  }

  /// Back to the lock screen.
  Future<void> leaveLock() async {
    overLock = false;
    _lockTimer?.cancel();
    notifyListeners();
    await phone.leaveLock();
  }

  /// Apps, messages…: Android asks for his PIN/fingerprint first.
  DateTime _unlockSaidNo = DateTime(2000);
  Future<bool> unlockPhone() async {
    if (!overLock) return true;
    if (DateTime.now().difference(_unlockSaidNo).inSeconds < 15) return false; // don't ask twice in a row
    final ok = await phone.askUnlock();
    if (!ok) _unlockSaidNo = DateTime.now();
    if (ok) {
      overLock = false;
      _lockTimer?.cancel();
      notifyListeners();
    }
    return ok;
  }

  /* ---------- messages ---------- */
  /// A message waiting for Hiro's "yes" (nothing is sent before that).
  Draft? draft;
  String? _draftSay; // read out after her reply: the exact words that will go
  final _announced = <String, DateTime>{};
  final _newMsgs = <String, List<ChatMsg>>{};
  List<ChatMsg>? _lastRead; // the messages she just read (for "read it all")

  /* ---------- phone moments: she notices like a roommate ---------- */
  final _momentAt = <String, DateTime>{};
  DateTime? _screenOffAt;
  final List<String> herDay = []; // what she did today while he was away (her brain knows)
  String _herDayKey = '';

  void _onMoment(String kind) {
    final now = DateTime.now();
    if (kind == 'screen_off') {
      _screenOffAt = now;
      return;
    }
    var key = kind;
    String? x;
    if (kind == 'unlock') {
      final away = _screenOffAt == null ? Duration.zero : now.difference(_screenOffAt!);
      _screenOffAt = null;
      if (now.hour < 4 || (now.hour == 4 && now.minute < 30)) {
        key = 'late_night';
      } else {
        x = whatIDid(away, now);
        if (x == null) return;
        key = 'back_home';
        if (_herDayKey != dayKey()) {
          _herDayKey = dayKey();
          herDay.clear();
        }
        herDay.add(x);
      }
    }
    const every = {'charging': 30, 'battery_low': 120, 'earphones': 30, 'late_night': 90, 'shaken': 1, 'shake': 1, 'back_home': 60};
    if (kind == 'shake') key = 'shaken';
    final last = _momentAt[key];
    if (last != null && now.difference(last).inMinutes < (every[key] ?? 30)) return;
    if (mode == 'dnd' || sleeping || listening || busy || _saying || cameraOn || locked) return;
    if (key != 'late_night' && key != 'battery_low' && bedtimeAt(now)) return; // quiet at night
    _momentAt[key] = now;
    const plain = {
      'charging': 'Yum, snack time 🔌 Thank you!',
      'battery_low': "I'm getting so weak… charge me soon, Hiro? 🪫",
      'earphones': 'Music time? 🎧',
      'late_night': "Hiro… it's so late 😴 Go to sleep!",
      'shaken': 'Whoa whoa! I\'m dizzy 😵‍💫',
    };
    final line = key == 'back_home' ? _own(key, "You're back! I $x 💜", x: x ?? '') : _own(key, plain[key] ?? '');
    if (line.isEmpty) return;
    unawaited(() async {
      // Unlocking: a moment for the screen to settle first.
      if (kind == 'unlock') await Future.delayed(const Duration(milliseconds: 1200));
      if (listening || busy || _saying) return;
      if (inBackground) unawaited(mini.say(line));
      await say(line, mood: key == 'battery_low' || key == 'late_night' ? 'gentle' : key == 'shaken' ? 'laugh' : 'happy');
    }());
  }

  /// A new message arrived: she says who, and reads it (if he wants that).
  void _onMessage(ChatMsg m) {
    if (!settings.tellMessages || mode == 'dnd' || sleeping || bedtimeAt(DateTime.now())) return;
    final k = '${m.app}|${m.who}|${m.group}';
    final last = _announced[k];
    final reading = settings.readMessages;
    // (Reading: each new one is read. Names only: once every 2 minutes per chat.)
    if (!reading && last != null && DateTime.now().difference(last) < const Duration(minutes: 2)) return;
    final waiting = _newMsgs.containsKey(k);
    (_newMsgs[k] ??= []).add(m);
    if (waiting) return; // a few in a row become one
    Timer(const Duration(seconds: 4), () async {
      final ms = _newMsgs.remove(k) ?? [m];
      final n = ms.length;
      _announced[k] = DateTime.now();
      var line = announceLine(m, n);
      if (reading) {
        final from = messageFrom(ms.last);
        final r = readAloudLine(ms, _own('msg_in', 'Hiro, $from says:', x: from));
        line = r.line;
        _lastRead = ms;
      }
      chat.add(ChatItem('note', '💬 ${line.replaceFirst('Hiro, ', '')}', soft: true));
      _saveChat();
      notifyListeners();
      // Never over him or over herself: she waits a little for a gap.
      for (var i = 0; i < 20 && (listening || busy || _saying); i++) {
        await Future.delayed(const Duration(seconds: 1));
      }
      if (listening || busy || _saying) return;
      if (inBackground) unawaited(mini.say('💬 ${m.who}'));
      await say(line, mood: 'neutral');
    });
  }

  @override
  Future<String> draftMessage(String app, String who, String text) async {
    who = who.trim();
    text = cleanMessage(text, who);
    if (text.isEmpty) return _draftSay = 'What should I tell $who?';
    final name = appName(app);
    final hit = latestFrom(await phone.messages(), who, app: name, needReply: true);
    if (hit != null) {
      // They wrote recently: answer through that message's own Reply.
      draft = Draft('reply', hit.app, hit.who, text, msgId: hit.id);
    } else {
      final c = findContact(settings.contacts, who);
      final num = (c?.phone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
      final use = name.isNotEmpty ? name : (num.isNotEmpty ? 'WhatsApp' : '');
      if (use == 'WhatsApp' || use == 'Messages') {
        if (num.isEmpty) return _draftSay = "I don't have $who's number yet. Tell me and I'll save it.";
        // The chat opens with the words already written; Send waits for his yes.
        await launcher.openUrl(use == 'WhatsApp' ? 'https://wa.me/$num?text=${Uri.encodeComponent(text)}' : 'sms:$num?body=${Uri.encodeComponent(text)}');
        draft = Draft('typed', use, c?.name ?? who, text);
      } else if (use.isEmpty) {
        return _draftSay = 'Which app should I use for $who? WhatsApp, Messenger, Instagram…?';
      } else {
        await launcher.openApp(use);
        draft = Draft('open', use, who, text);
        _draftSay = 'Open your chat with $who, then say "type it" and I\'ll write: “$text”';
        return '📝 For $who on $use: “$text”\nOpen the chat, then say "type it".';
      }
    }
    _draftSay = draft!.confirm;
    return '📝 ${draft!.confirm}\nSay "yes" to send, or "no".';
  }

  @override
  Future<String> typeInChat(String text) async {
    text = cleanMessage(text, '');
    if (text.isEmpty) return 'What should I write?';
    if (!await phone.touchReady()) return 'Turn on my touch helper first (Settings → Messages), then I can type for you.';
    if (!await _typeShown(text)) return "I can't find a chat box on the screen. Open the chat first, okay?";
    draft = Draft('typed', '', '', text);
    _draftSay = 'Written: “$text” Send it?';
    return '📝 $_draftSay';
  }

  /// "yes" / "no" for a waiting message, "type it", and "type: …".
  Future<String?> _messageQuick(String text) async {
    final t = quickText(text);
    if (draft != null && !draft!.fresh) draft = null;
    final d = draft;
    if (d != null) {
      if (d.how == 'open' && (typeIt.hasMatch(t) || yesSend.hasMatch(t))) return _typeDraft();
      if (yesSend.hasMatch(t)) return _sendDraft();
      if (noSend.hasMatch(t)) {
        draft = null;
        if (d.how == 'typed') unawaited(phone.typeText('')); // clear the box
        return 'Okay, not sent.';
      }
    }
    final words = typeWords(text);
    if (words != null && overLock && !await unlockPhone()) return 'Unlock your phone first, then I can type for you.';
    if (words != null) {
      _draftSay = null;
      return typeInChat(words);
    }
    return null;
  }

  Future<String> _typeDraft() async {
    final d = draft!;
    if (!await phone.touchReady()) return 'Turn on my touch helper first (Settings → Messages), then say "type it" again.';
    if (!await _typeShown(d.text)) return "I can't find the chat box. Open your chat with ${d.who}, then say \"type it\".";
    draft = d.typed();
    return 'Written: “${d.text}” Send it?';
  }

  @override
  Future<String> draftCall(String who, String number) async {
    draft = Draft('call', '', who, number);
    _draftSay = draft!.confirm;
    return '📞 ${draft!.confirm}\nSay "yes" to call, or "no".';
  }

  Future<String> _sendDraft() async {
    final d = draft!;
    draft = null;
    if (d.how == 'tap') {
      final hit = await _tapShown(d.text);
      return hit.isEmpty ? "I can't find “${d.text}” on the screen anymore." : '👆 Pressed “$hit”';
    }
    if (d.how == 'call') {
      if (overLock && !await unlockPhone()) return 'Unlock your phone first, then I can call ${d.who}.';
      final rang = await phone.call(d.text);
      return rang ? 'Calling ${d.who} 📞' : 'The number is ready: tap the green button to call ${d.who}.';
    }
    final to = d.who.isEmpty ? '' : ' to ${d.who}';
    if (d.how == 'reply') {
      final ok = await phone.replyMessage(d.msgId, d.text);
      return ok ? _own('sent', 'Sent$to ✓', x: d.who.isEmpty ? 'them' : d.who) : "Hmm, ${d.app} didn't take it. Open the chat and say \"type: ${d.text}\".";
    }
    if (!await phone.touchReady()) return "It's written in the chat. Tap Send yourself (my touch helper is off: Settings → Messages).";
    final box = await phone.boxText();
    if (box == null) return "I can't see the chat box right now. Tap Send yourself, okay?";
    String norm(String x) => x.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (norm(box) != norm(d.text)) return "The words in the box changed, so I won't press Send myself. Tap Send if it looks right.";
    final ok = await phone.tapSend();
    return ok ? _own('sent', 'Sent$to ✓', x: d.who.isEmpty ? 'them' : d.who) : "I couldn't find the Send button. Tap it yourself, okay?";
  }

  /* ---------- instant commands (no brain needed) ---------- */
  /// Returns what to say (or '' to say nothing), or null if it isn't one.
  Future<String?> _quick(String text) async {
    final t = quickText(text);
    final inReels = inBackground && const ['video', 'social'].contains(_appKind);
    final net = netCommand(t);
    if (net != null) return network(net.what, net.on);
    // "Turn off data and turn on wifi": both, one after the other.
    final nets = t.split(RegExp(r'\s+(?:and|then|and then)\s+')).map(netCommand).toList();
    if (nets.length > 1 && nets.every((n) => n != null)) {
      final said = <String>[];
      for (final n in nets) {
        said.add(await network(n!.what, n.on));
      }
      return said.where((x) => x.isNotEmpty).join(' ');
    }
    // "Stop" while she's doing a task in his apps.
    if (_taskRunning && RegExp(r'^(?:(?:no|okay|ok|please|just) )?(?:stop|cancel|stop it|stop that|enough|wait|leave it|never ?mind|forget it)(?: it| now| that| please)?$').hasMatch(t)) {
      _taskStop = true;
      return '⏹️ Stopped.';
    }
    // Anything else he says while she works guides the task ("no, the second one").
    if (_taskRunning && text.trim().isNotEmpty) {
      _taskNotes.add(text.trim());
      return '👍';
    }
    // "Tap Reels", "press search": straight to the button (another app on screen).
    if (inBackground) {
      final tap = RegExp(r'^(?:tap|press|click|hit)(?: on)?(?: the)? (.{1,40}?)(?: button| tab| icon)?$').firstMatch(t);
      if (tap != null) return screenDo('tap ${tap.group(1)}');
      if (RegExp(r'^scroll(?: (?:down|up))?$').hasMatch(t) && !inReels) return screenDo(t == 'scroll' ? 'scroll down' : t);
    }
    // "Read it all": the whole of the message she just read.
    if (_lastRead != null && RegExp(r'^(?:read (?:it|them|the (?:whole )?(?:message|thing|rest))(?: all| again| fully)?|read it all|read all of it|the whole (?:message|thing)|read the rest)$').hasMatch(t)) {
      final words = _lastRead!.map((x) => x.text.trim()).where((x) => x.isNotEmpty && !secretCode(x)).join(' … ');
      return words.isEmpty ? 'There was nothing more to read.' : '“$words”';
    }
    if (inReels || _autoScroll != null) {
      final every = RegExp(r'keep (?:on )?scrolling(?: every (\d+) ?(?:s|sec|secs|seconds)?)?').firstMatch(t);
      if (every != null) return reel('auto ${every.group(1) ?? ''}'.trim());
      if (RegExp(r'^(stop( scrolling)?|that.?s enough|enough)$').hasMatch(t)) return reel('stop');
      if (RegExp(r'^((go to (the )?)?next( one| reel| video| short)?|scroll( down)?|skip( it| this( one| reel| video)?)?|swipe( up)?)$').hasMatch(t)) return reel('next');
      if (RegExp(r'^(go back|back|((go )?(back )?to )?(the )?(previous|last)( one| reel| video| short)?|scroll up|swipe down)$').hasMatch(t)) return reel('back');
      if (RegExp(r'^(like( it| this| that)?|like (this|the|that) (reel|video|post|one)|double tap|heart it)$').hasMatch(t)) return reel('like');
      if (RegExp(r'^(pause( it)?|play( it)?|resume)$').hasMatch(t)) return reel('pause');
    }
    // Music controls, instantly (any app that's playing).
    // (In camera mode "be quiet" means stop commenting, not stop the music.)
    if (isAndroid && !inReels && cameraCommand(t, cameraOn: cameraOn) == null) {
      final mk = musicCommand(t);
      // (Asks the phone "is music playing?" only when it sounds like a music command.)
      final musicWord = mk != null && (RegExp(r'\b(music|song|songs|track)\b').hasMatch(t) || songPlayer.active || await phone.musicPlaying());
      final playSongs = mk == 'play' && RegExp(r'\b(music|song|track)\b').hasMatch(t) && !songPlayer.active; // "play music" → her songs, below
      // ("go back" / "back" alone mean the phone's back button unless music is playing.)
      final bareBack = RegExp(r'^(go )?back$').hasMatch(t);
      if (mk != null && (musicWord || mk == 'next' || (mk == 'previous' && !bareBack)) && !playSongs) {
        final kind = mk;
        await musicKey(phone, kind);
        return switch (kind) {
          'pause' => _own('music_pause', 'Paused ⏸️'),
          'play' => _own('music_play', 'Playing ▶️'),
          'next' => _own('music_next', 'Next song ⏭️'),
          _ => _own('music_prev', 'Previous song ⏮️'),
        };
      }
    }
    // "Play Coldplay" / "play some music": straight to the music, no brain needed
    // (so it still works when her free brain messages are used up).
    if (!inReels) {
      final song = playRequest(t);
      if (song != null) {
        final ability = abilities.firstWhere((a) => a.id == 'music play');
        final n = await ability.run(song, this);
        if (n == null) return null;
        if (n.text.isNotEmpty) chat.add(ChatItem('note', n.text, url: n.url, button: n.buttonLabel, soft: n.soft));
        if (n.url != null && !n.soft) unawaited(launcher.openUrl(n.url!));
        final name = anySong(song) ? 'some music' : song;
        if (n.text.contains("isn't in your songs")) {
          final near = RegExp(r'Did you mean "(.+?)"\?').firstMatch(n.text);
          return near != null
              ? 'Hmm, I can\'t find "$song" in your songs. Did you mean "${near[1]}"? Say "play ${near[1]}".'
              : 'Sorry Hiro, "$song" isn\'t in your songs. Want me to find it on YouTube? The button is in the chat.';
        }
        if (n.text.contains('no songs saved')) return "Hmm, I can't find any songs saved on your phone, Hiro.";
        if (!n.text.startsWith('🎵 Playing')) return n.url != null && !n.soft ? "I'll find $name on YouTube for you 🎵" : '';
        final also = RegExp(r'\(also one by (.+): say "next" for it\)').firstMatch(n.text);
        if (also != null) {
          final playing = n.text.replaceFirst('🎵 Playing: ', '').replaceFirst(also[0]!, '').replaceAll(' · ', ' by ').trim();
          return 'Playing $playing 🎵 There\'s also one by ${also[1]}. Say "next" if you wanted that one.';
        }
        return _own('play_song', 'Playing $name 🎵', x: name);
      }
    }
    // Camera mode by voice: open/close it, comments on/off.
    final camAsk = cameraCommand(t, cameraOn: cameraOn);
    if (camAsk != null) return _cameraAsk(camAsk);
    // Her own screens: chat, Today, Settings (instant, silent).
    final screen = screenCommand(t);
    if (screen != null && !cameraOn && !inBackground) {
      _askScreen(screen);
      return '';
    }
    // "Open Insta and open Reels": the app, then the button (no brain needed).
    final combo = await _openThenTap(t);
    if (combo != null) return combo;
    // Switching and closing apps (instant, no brain).
    final appAsk = isAndroid && !cameraOn ? appCommand(t) : null;
    if (appAsk != null) {
      final done = await _appAsk(appAsk.kind, appAsk.name);
      if (done != null) return done;
      // "Open reels" / "go to search" inside an app: not an app, so it's a button there.
      if (appAsk.kind == 'switch' && inBackground && appAsk.name.isNotEmpty && await phone.touchReady()) {
        for (final n in tapNames(appAsk.name)) {
          if (await phone.labelSpot(n) != null) return screenDo('tap $n');
        }
      }
    }
    // "Yura, hide" / "Yura, come back": tiny Yura hides until he calls her back.
    if (RegExp(r'^(?:please )?(hide|go hide|hide (?:yourself|tiny yura|now)|disappear|vanish)(?: please)?$').hasMatch(t)) {
      tinyHidden = true;
      await mini.hide();
      return _own('hide', 'Hiding. Say "Yura, come back" when you want me 💙');
    }
    if (RegExp(r'^(?:please )?(come back|come out|show yourself|bring tiny yura back|appear)(?: please)?$').hasMatch(t)) {
      tinyHidden = false;
      if (inBackground) {
        await _showMini();
        await Future.delayed(const Duration(milliseconds: 800));
      }
      return _own('come_back', "I'm back 💙");
    }
    final theme = RegExp(r'^(?:turn on |switch to |use |go )?(dark|light|night)(?: mode| theme)?(?: on| please)?$').firstMatch(t);
    if (theme != null) return _own('dark_mode', 'I always stay in dark mode 🌙');
    final torch = torchCommand(t);
    if (torch != null && isAndroid) {
      await phone.torch(torch);
      return torch ? _own('torch_on', 'Torch on 🔦') : _own('torch_off', 'Torch off.');
    }
    final vol = volumeCommand(t);
    if (vol != null && isAndroid) {
      await phone.volume(vol);
      return switch (vol) {
        'up' => _own('vol_up', 'Louder 🔊'),
        'down' => _own('vol_down', 'Quieter 🔉'),
        'max' => _own('vol_max', 'Full volume 🔊'),
        'mute' => _own('vol_mute', 'Muted 🔇'),
        _ => _own('vol_on', 'Sound on 🔊'),
      };
    }
    return null;
  }

  /* ---------- reels: tiny Yura scrolls for Hiro ---------- */
  Timer? _autoScroll;

  void _stopAutoScroll() {
    _autoScroll?.cancel();
    _autoScroll = null;
  }

  /// Press / scroll / type on the screen he's looking at (touch helper).
  @override
  Future<String> screenDo(String what) async {
    if (!isAndroid) return 'I can only do that on your phone.';
    if (!await phone.touchReady()) {
      unawaited(alarms.showNow('Yura 👆', 'Turn on "Yura touch helper" so I can press buttons for you.'));
      await phone.openTouchSettings();
      return 'To press buttons for you I need my touch helper: turn on "Yura touch helper" in the page I opened. Then ask me again! 💙';
    }
    final pkg = await phone.screenApp();
    if (RegExp(r'bank|bnb|\bpay|wallet|upi|mbob|tbank|password|authenticator|keepass|vault|packageinstaller|permissioncontroller', caseSensitive: false).hasMatch(pkg)) {
      return "I don't press buttons in bank, payment or password apps. Those are yours to tap 🔒";
    }
    final m = RegExp(r'^(tap|press|click|open|scroll|type|write)\s*(.*)$', caseSensitive: false).firstMatch(what.trim());
    final verb = (m?.group(1) ?? 'tap').toLowerCase();
    final rest = (m?.group(2) ?? what).trim();
    if (verb == 'scroll') {
      await _swipe(rest.toLowerCase().startsWith('up') ? 'back' : 'next');
      return '';
    }
    if (verb == 'type' || verb == 'write') {
      if (rest.isEmpty) return '';
      return await _typeShown(rest) ? '' : "I couldn't find a box to type in.";
    }
    if (rest.isEmpty) return '';
    // Sending, paying, deleting, posting…: only after his "yes".
    if (riskyButton(rest)) {
      draft = Draft('tap', '', '', rest);
      _draftSay = draft!.confirm;
      return '👆 ${draft!.confirm} Say "yes", or "no".';
    }
    // The app may still be opening: she looks for a few seconds.
    // "Open Insta and tap Reels" from her brain: the app may still be opening
    // (old phones are slow), so first wait until it's in front of her.
    for (var i = 0; i < 16 && await phone.screenApp() == _ownPkg; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
    }
    // ("The heart" is the like button, "the plus" makes a new post…)
    final names = tapNames(rest);
    for (var i = 0; i < 10; i++) {
      for (final n in names) {
        if (await phone.labelSpot(n) != null) {
          final hit = await _tapShown(n);
          if (hit.isNotEmpty) return '';
        }
      }
      await Future.delayed(const Duration(milliseconds: 500));
    }
    final seen = (await phone.screenLabels()).take(12).join(', ');
    return seen.isEmpty ? "I can't find “$rest” on the screen." : "I can't find “$rest”. I can see: $seen.";
  }

  /// Her brain finds the song he means among his saved songs (any language).
  @override
  Future<int?> pickSong(String asked, List<String> names) async {
    if (!settings.hasBrain || names.isEmpty) return null;
    try {
      final raw = await think(
        settings: settings,
        system: (stable: 'You match a song request to a list of song names. Names and requests can be in any language or script, translated, or spelled by sound (e.g. "phool" = "फूल", "gangnam style" = "강남스타일", "tum hi ho" = "तुम ही हो").', context: ''),
        history: [
          (
            role: 'hiro',
            text: 'Request: "$asked"\nSongs:\n${[for (var i = 0; i < names.length; i++) '${i + 1}. ${names[i]}'].join('\n')}\n'
                'Answer with ONLY the number of the matching song, or 0 if none matches.',
          ),
        ],
      );
      final n = int.tryParse(RegExp(r'\d+').firstMatch(raw)?.group(0) ?? '');
      return n == null || n == 0 ? null : n - 1;
    } catch (_) {
      return null;
    }
  }

  bool _taskStop = false, _taskRunning = false;
  final _taskNotes = <String>[]; // what he says while she works on a task
  static final _noTouchApps = RegExp(r'bank|bnb|\bpay|wallet|upi|mbob|tbank|password|authenticator|keepass|vault|packageinstaller|permissioncontroller', caseSensitive: false);

  /// The screen he's looking at, for her brain (never bank or password apps).
  Future<String> _screenNow() async {
    if (!await phone.touchReady()) return '';
    final pkg = await phone.screenApp();
    if (_noTouchApps.hasMatch(pkg)) return '';
    final words = await phone.screenText();
    if (words.isEmpty) return '';
    return 'SCREEN NOW (what Hiro is looking at in ${launcher.nameOf(pkg) ?? pkg}; [button] = can be pressed):\n$words';
  }

  /// A whole task in his apps, step by step: she reads the screen, picks one
  /// step, does it, shows it on tiny Yura, looks again. "Stop" ends it; a
  /// button that sends, pays, posts or deletes waits for his "yes".
  @override
  Future<String> screenTask(String goal) async {
    if (!isAndroid) return 'I can only do that on your phone.';
    if (!await phone.touchReady()) return screenDo('tap'); // (asks for the touch helper)
    if (_taskRunning) return "I'm still doing the last task. Say \"stop\" first if you want a new one.";
    _taskStop = false;
    _taskRunning = true;
    // In the background, so she still hears "Yura, stop" while she works.
    unawaited(() async {
      String result;
      try {
        result = await _runTask(goal);
      } catch (_) {
        result = "Something went wrong on that screen, so I stopped.";
      } finally {
        _taskRunning = false;
      }
      chat.add(ChatItem('yura', result));
      _saveChat();
      notifyListeners();
      if (inBackground) unawaited(mini.say(result));
      await say(result, mood: 'happy');
    }());
    return '';
  }

  Future<String> _runTask(String goal) async {
    final steps = <String>[];
    void show(String s) {
      if (inBackground) {
        unawaited(mini.say(s, ms: 1600));
      } else {
        _showCaption(s, hideAfter: const Duration(milliseconds: 1600));
      }
    }

    _taskNotes.clear();
    String? seen; // the screen she already read while waiting for it to change
    for (var i = 0; i < 15; i++) {
      if (_taskStop) return '⏹️ Stopped.';
      final pkg = await phone.screenApp();
      if (_noTouchApps.hasMatch(pkg)) return "This is a bank, payment or password app: that part is yours to do 🔒";
      final screen = seen ?? await phone.screenText();
      seen = null;
      // What Hiro said while she works ("no, the second one") guides her next step.
      final guide = _taskNotes.isEmpty ? '' : '\nHIRO JUST SAID (follow this): ${_taskNotes.join(' / ')}';
      _taskNotes.clear();
      final raw = await think(settings: settings, system: (stable: taskRules, context: ''), history: [(role: 'hiro', text: '${taskPrompt(goal, launcher.nameOf(pkg) ?? pkg, screen, steps)}$guide')]);
      if (_taskStop) return '⏹️ Stopped.';
      final s = parseStep(raw);
      switch (s.verb) {
        case 'done':
        case 'ask':
          return s.arg.isEmpty ? '✓ Done' : s.arg;
        case 'open':
          show('📱 ${s.arg}');
          final r = await launcher.openApp(s.arg);
          steps.add(r.error == null ? 'open ${s.arg}' : 'open ${s.arg} (FAILED)');
          await Future.delayed(const Duration(milliseconds: 1800));
          continue;
        case 'tap':
          if (riskyButton(s.arg)) {
            // The last step that sends/pays/posts/deletes: his yes first.
            draft = Draft('tap', '', '', s.arg);
            _draftSay = draft!.confirm;
            return '👆 Almost done: ${draft!.confirm} Say "yes", or "no".';
          }
          show('👆 ${s.arg}');
          final hit = await _tapShown(s.arg);
          steps.add(hit.isEmpty ? 'tap ${s.arg} (NOT FOUND)' : 'tap $hit');
        case 'type':
          show('⌨️ ${s.arg}');
          steps.add(await _typeShown(s.arg) ? 'type ${s.arg}' : 'type (NO BOX)');
        case 'scroll':
          show(s.arg == 'up' ? '⬆️' : '⬇️');
          await _swipe(s.arg == 'up' ? 'back' : 'next');
          steps.add('scroll ${s.arg}');
        case 'back':
          show('↩️');
          await phone.globalAction('back');
          steps.add('back');
      }
      // On as soon as the screen changes (up to ~1.6 s), not a fixed wait.
      for (var w = 0; w < 7; w++) {
        await Future.delayed(const Duration(milliseconds: 230));
        final now = await phone.screenText();
        if (now != screen) {
          await Future.delayed(const Duration(milliseconds: 200)); // let it finish drawing
          seen = await phone.screenText();
          break;
        }
      }
    }
    return "I tried for a while but couldn't finish. I got to: ${steps.take(12).join(' → ')}";
  }

  /// Wi-Fi or mobile data on/off, herself (no Settings page for him).
  @override
  Future<String> network(String what, bool on) async {
    if (!isAndroid) return 'I can only do that on your phone.';
    final name = what == 'wifi' ? 'Wi-Fi' : 'Mobile data';
    final r = await phone.network(what, on);
    switch (r) {
      case 'done':
      case 'maybe':
        return _own(on ? 'net_on' : 'net_off', '$name ${on ? 'on' : 'off'} ✓', x: name);
      case 'already':
        return '$name is already ${on ? 'on' : 'off'} 👍';
      case 'touch':
        unawaited(alarms.showNow('Yura 📶', 'Turn on "Yura touch helper" so I can switch Wi-Fi and data for you.'));
        await phone.openTouchSettings();
        return 'To switch $name myself I need my touch helper: turn on "Yura touch helper" in the page I opened. Then ask me again! 💙';
      default:
        await launcher.intent(what == 'wifi' ? 'android.settings.WIFI_SETTINGS' : 'android.settings.DATA_ROAMING_SETTINGS');
        return "I couldn't find the $name switch on this phone, so I opened its page: tap the switch there.";
    }
  }

  /// A real song: the request goes to the free Gemini app (it makes a 30 s
  /// song with music and singing). Copied too, in case it opens empty.
  @override
  Future<String> makeSong(String request) async {
    final text = 'Create a song. ${request.trim()}';
    await Clipboard.setData(ClipboardData(text: text));
    if (!isAndroid) return 'I copied the song request: paste it into Gemini 🎵';
    try {
      await AndroidIntent(
        action: 'android.intent.action.SEND',
        type: 'text/plain',
        package: 'com.google.android.apps.bard',
        arguments: {'android.intent.extra.TEXT': text},
        flags: [Flag.FLAG_ACTIVITY_NEW_TASK],
      ).launch();
      return '🎵 Opened Gemini with your song request: just press Send. (It\'s copied too, if the box is empty: long-press → Paste.)';
    } catch (_) {
      try {
        await AndroidIntent(action: 'android.intent.action.VIEW', data: 'https://gemini.google.com/app', flags: [Flag.FLAG_ACTIVITY_NEW_TASK]).launch();
        return '🎵 The Gemini app isn\'t on this phone, so I opened Gemini in the browser. Your song request is copied: long-press the box → Paste → Send.';
      } catch (_) {
        return '🎵 Your song request is copied. Open Gemini, paste it and press Send.';
      }
    }
  }

  @override
  Future<String> reel(String cmd) async {
    if (!isAndroid) return "I can only scroll on your phone.";
    final c = cmd.trim().toLowerCase();
    if (c == 'stop') {
      final was = _autoScroll != null;
      _stopAutoScroll();
      return was ? 'Okay, I stopped scrolling.' : '';
    }
    if (!await phone.touchReady()) {
      unawaited(alarms.showNow('Yura 📱', 'Turn on "Yura touch helper" so tiny Yura can scroll for you.'));
      await phone.openTouchSettings();
      return 'I need my touch helper first: turn on "Yura touch helper" in the page I opened (Installed apps → Yura touch helper → On). Then ask me again! 💙';
    }
    if (!inBackground || !const ['video', 'social'].contains(_appKind)) {
      return 'Open your reels or videos first, then tell me to scroll. I only scroll in video apps. 💙';
    }
    if (c.startsWith('auto')) {
      final n = int.tryParse(c.replaceAll(RegExp(r'[^0-9]'), ''));
      if (n != null) settings.scrollEvery = n.clamp(5, 120);
      _stopAutoScroll();
      _autoScroll = Timer.periodic(Duration(seconds: settings.scrollEvery), (_) {
        if (!inBackground || !const ['video', 'social'].contains(_appKind)) return _stopAutoScroll();
        unawaited(_swipe('next'));
      });
      await _swipe('next');
      return 'Keep scrolling: every ${settings.scrollEvery} seconds. Say "stop" when you want.';
    }
    final kind = switch (c) {
      'next' || 'scroll' || 'down' => 'next',
      'back' || 'previous' || 'up' => 'back',
      'like' => 'like',
      'pause' || 'play' => 'pause',
      _ => '',
    };
    if (kind.isEmpty) return '';
    await _swipe(kind);
    return '';
  }

  /// Tiny Yura hops to the button and reaches for it (so he sees what she
  /// presses), then the real press happens under her hands.
  Future<String> _tapShown(String label) async {
    final at = await phone.labelSpot(label);
    if (at != null) await mini.point(at.x, at.y);
    return phone.tapLabel(label);
  }

  /// Same for typing: she runs to the box first.
  Future<bool> _typeShown(String text) async {
    final at = await phone.boxSpot();
    if (at != null) await mini.point(at.x, at.y);
    return phone.typeText(text);
  }

  /// Tiny Yura runs over and pushes the reel (or feed, or page), then the swipe happens under her.
  Future<void> _swipe(String kind) async {
    await mini.reel(kind);
    await Future.delayed(Duration(milliseconds: kind == 'next' || kind == 'back' ? 520 : 300));
    await phone.gesture(kind);
  }

  /* ---------- morning brief ---------- */
  String _briefDay = '';

  Future<void> _maybeBrief() async {
    final now = DateTime.now();
    if (!settings.morningBrief || !settings.hasBrain || inBackground || busy || listening || sleeping || locked) return;
    if (now.hour < 7 || now.hour >= 11 || _briefDay == dayKey()) return;
    _briefDay = dayKey();
    await Store.setString('briefDay', _briefDay);
    await send(
      "Good morning! Give me my morning brief: today's weather here, then the top Bhutan news, world news and tech news, one short line each, and cheer for me for today's work.",
    );
  }

  void _addNote(String text) {
    chat.add(ChatItem('note', text));
    notifyListeners();
  }

  void newChat() {
    _sayToken++;
    voice.stop();
    chat = [];
    _saveChat();
    if (mode != 'normal') setMode('normal');
    _addNote(openingLine());
  }

  void _saveChat() {
    final keep = chat.where((c) => c.role != 'note').toList();
    Store.saveList('chat', keep.skip(max(0, keep.length - 80)).map((c) => c.toJson()).toList());
  }

  /* ---------- speaking first ---------- */
  String openingLine() {
    final h = DateTime.now().hour;
    final hi = h < 5
        ? 'Still awake, Hiro? Humph… I\'m here.'
        : h < 12
        ? 'Good morning, Hiro!'
        : h < 17
        ? 'Good afternoon, Hiro!'
        : 'Good evening, Hiro!';
    final w = weather.temp != null ? " It's ${weather.temp}° and ${weather.description} in ${weather.city}." : '';
    final umbrella = ['rain', 'storm'].contains(weatherKind) ? ' Take an umbrella if you go out!' : '';
    final open = life.tasks.where((t) => !t.done && t.date.compareTo(dayKey()) <= 0).length;
    final tasks = open > 0 ? ' You have $open thing${open > 1 ? 's' : ''} on your plan today.' : '';
    final next = life.reminders.firstOrNull;
    final rem = next != null && next.at.difference(DateTime.now()).inHours < 12 ? ' Next reminder: ${next.text}, ${niceWhen(next.at)}.' : '';
    final tail = settings.hasBrain
        ? ' Tap me or press the mic to talk.'
        : " I'm using my demo brain for now. Add your free Gemini key in Settings to wake me up properly!";
    return '$hi$w$umbrella$tasks$rem$tail';
  }

  Future<void> _checkReminders() async {
    for (final r in life.due()) {
      final late = DateTime.now().difference(r.at).inMinutes > 3;
      await life.markFired(r);
      final line = late ? 'Hiro, you missed a reminder from ${niceWhen(r.at)}: ${r.text}' : 'Hiro! Reminder: ${r.text}';
      _addNote('⏰ $line');
      unawaited(say(line, mood: 'serious'));
    }
  }

  void _routine() {
    if (sleeping) return;
    if (!settings.routine || DateTime.now().millisecondsSinceEpoch < _holdPlaceUntil) return;
    if (modePlaces[mode] != null && places.containsKey(modePlaces[mode])) return;
    final h = DateTime.now().hour;
    final wet = ['rain', 'storm', 'snow'].contains(weatherKind);
    final want = (h >= 6 && h < 10 && !wet && visitable.contains('garden'))
        ? 'garden'
        : (h >= 17 && h < 22 && visitable.contains('cafe'))
        ? 'cafe'
        : 'room';
    setPlace(want);
  }

  int _lastBreak = 0;
  String _briefNotified = '';
  String _lastNight = '';
  String _wrapDay = '';
  void _checkIns() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final hour = DateTime.now().hour;
    // Bedtime: late at night, after a few quiet minutes, she goes to bed by herself.
    if (!sleeping && !pajamas && _bedtime() && !busy && !speaking && !listening && now - _lastActive > 5 * 60 * 1000) goToSleep();
    // Morning: she gets up by herself.
    if ((sleeping || pajamas) && hour == 7) {
      sleeping = false;
      pajamas = false; // morning: up and dressed
      notifyListeners();
    }
    // Woken in the daytime: after a while she gets dressed.
    if (pajamas && !sleeping && !_bedtime() && now - _pajamasSince > 30 * 60 * 1000) {
      pajamas = false;
      notifyListeners();
    }
    // A focus session finished: log it and cheer.
    final tr = extras.tracker;
    if (tr.focusFinished) {
      unawaited(
        tr.endFocus().then((log) {
          if (log == null) return;
          setActivity('cheer', length: const Duration(minutes: 2));
          final week = tr.focusSince(DateTime.now().subtract(Duration(days: DateTime.now().weekday - 1)))[log.project] ?? log.minutes;
          final line =
              'Done! ${log.minutes} minutes on ${log.project} 🎉 That\'s ${week >= 60 ? '${week ~/ 60}h ${week % 60}m' : '$week min'} on it this week. Stretch and drink some water, Boss!';
          _addNote(line);
          if (inBackground) {
            unawaited(mini.say(line));
          } else {
            say(line, mood: 'happy');
          }
        }),
      );
    }
    if (sleeping || mode == 'dnd' || busy) return;
    // 9:30 pm: a gentle "how was your day?" wrap-up.
    final dt = DateTime.now();
    if (settings.nightWrap && dt.hour == 21 && dt.minute >= 30 && _wrapDay != dayKey()) {
      _wrapDay = dayKey();
      unawaited(Store.setString('wrapDay', _wrapDay));
      if (inBackground) {
        unawaited(alarms.showNow('Yura 🌙', 'How was your day, Hiro? Open me and say "wrap up my day".'));
      } else {
        _addNote('🌙 Say "wrap up my day" and I\'ll go over today with you.');
      }
    }
    if (settings.morningBrief && hour == 7 && DateTime.now().minute < 2 && _briefDay != dayKey() && _briefNotified != dayKey()) {
      _briefNotified = dayKey();
      unawaited(alarms.showNow('Yura ☀️', 'Good morning, Hiro! Your morning brief is ready. Open me and I\'ll read it to you.'));
    }
    if (!inBackground) unawaited(_maybeBrief());
    final active = now - _lastActive < 10 * 60 * 1000;
    if (active && !tr.focusing && now - _sessionStart > 90 * 60 * 1000 && now - _lastBreak > 90 * 60 * 1000) {
      _lastBreak = now;
      final line = ([
        'Hiro, you\'ve been at it for an hour and a half. Stand up, stretch, drink some water. I\'ll wait.',
        'Break time! Humph, don\'t look at me like that. Your eyes need a rest. Five minutes.',
      ]..shuffle()).first;
      _addNote(line);
      say(line, mood: 'gentle');
    }
    final h = DateTime.now().hour;
    if ((h >= 23 || h < 2) && active && _lastNight != dayKey()) {
      _lastNight = dayKey();
      final line = _own('bedtime', "It's getting late, Hiro. Get some sleep, okay?");
      _addNote(line);
      say(line, mood: 'gentle');
    }
  }

  /* ---------- AbilityContext ---------- */
  @override
  Future<void> saveSettings() async {
    await SettingsStore.save(settings);
    // Changed by voice? Start or stop "Hey Yura" to match.
    final wantEar = settings.wakeWord;
    if (loaded && !wakeWords.paused && ((wantEar && !wakeWords.running) || (!settings.wakeWord && wakeWords.running))) unawaited(startWakeWord());
    if (loaded && !settings.miniYura) unawaited(mini.hide());
    notifyListeners();
  }

  Future<void> saveKeys() => SettingsStore.saveKeys(settings);

  List<Map<String, String>> voiceList = [];
  @override
  void nextVoice() {
    if (voiceList.isEmpty) return;
    final i = voiceList.indexWhere((v) => v['name'] == settings.voice);
    settings.voice = voiceList[(i + 1) % voiceList.length]['name']!;
  }

  Future<void> loadVoices() async {
    voiceList = await voice.voices();
    notifyListeners();
  }

  @override
  void onLifeChanged() => notifyListeners();
  @override
  Future<void> scheduleReminder(Reminder r) async {
    await alarms.askPermissions();
    await alarms.schedule(r);
  }

  @override
  Future<void> cancelReminder(Reminder r) => alarms.cancel(r);

  @override
  void dispose() {
    _chatTimer?.cancel();
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }
}
