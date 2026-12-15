// Tiny Yura: a little chibi Yura who lives over Hiro's other apps.
// She wears her season's outfit (winter coat, spring cardigan, summer dress,
// autumn beret), pajamas at night and her kira on special days.
// - "Hey Yura, scroll": she runs to the middle and pushes the reel up.
// - In an app she hops up and sits on top of it (her own spot per app).
// - When there's no app (home screen) she falls down, lands, gets angry
//   ("Why didn't you warn me?!") and then walks around on the bottom.
// - She hides in private apps (chats, banking, camera, settings…).
// - Shows little speech bubbles ("Watch with me" reactions, her mood).
// - Tap: talk. Drag: move her. Long-press: hide.
// Runs in its own small Flutter engine inside the overlay window.
import 'dart:async';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import '../core/scenes.dart' show bedtimeAt;

const _w = 96.0, _h = 140.0; // her window when quiet
const _bw = 230.0, _bh = 210.0; // window while a speech bubble shows

class MiniYuraApp extends StatelessWidget {
  const MiniYuraApp({super.key});
  @override
  Widget build(BuildContext context) => const MaterialApp(
        debugShowCheckedModeBanner: false,
        color: Colors.transparent,
        home: Material(color: Colors.transparent, child: MiniYura()),
      );
}

class MiniYura extends StatefulWidget {
  const MiniYura({super.key});
  @override
  State<MiniYura> createState() => _MiniYuraState();
}

class _MiniYuraState extends State<MiniYura> with SingleTickerProviderStateMixin {
  String _pose = 'wave'; // stand, wave, sit, listen, think, sleep, fall, angry, dance, push
  String _outfit = _seasonNow(); // winter, spring, summer, autumn, night, kira
  String _weather = 'clear';
  int _temp = 99;

  static String _seasonNow() {
    final now = DateTime.now();
    if (bedtimeAt(now)) return 'night';
    final m = now.month;
    return m >= 3 && m <= 5 ? 'spring' : m >= 6 && m <= 8 ? 'summer' : m >= 9 && m <= 11 ? 'autumn' : 'winter';
  }

  /// Her picture for a pose, in today's outfit.
  String _asset() {
    if (_outfit == 'kira') return 'assets/tiny/kira.webp';
    final o = _outfit;
    final pose = _jump == 'crouch'
        ? 'crouch'
        : _jump == 'air'
            ? 'jump'
            : switch (_pose) {
                'sit' || 'think' => 'sit',
                'fall' => 'fall',
                'angry' => 'angry',
                'dance' => 'dance',
                'push' => 'jump',
                'sleep' => 'sleep',
                _ => _weatherPose ? 'weather' : 'wave',
              };
    if (pose == 'sleep') return 'assets/tiny/night_weather.webp';
    if (o == 'night' && pose == 'weather') return 'assets/tiny/night_wave.webp';
    return 'assets/tiny/${o}_$pose.webp';
  }

  /// Standing in bad weather: umbrella (spring/summer rain), shivering (winter cold), a maple leaf (autumn).
  bool get _weatherPose => switch (_outfit) {
        'spring' || 'summer' => const ['rain', 'storm'].contains(_weather),
        'winter' => _weather == 'snow' || _temp <= 3,
        'autumn' => DateTime.now().minute % 10 < 3, // now and then she plays with a leaf
        _ => false,
      };
  String _told = 'idle'; // what the main app says she's doing
  String _kind = 'other'; // which kind of app is open
  String _bubble = '';
  bool _bubbleOpen = false, _onFloor = true, _moving = false;
  DateTime _since = DateTime.now();
  double _x = 0, _y = 0, _sw = 360, _sh = 740; // her position and the screen (dp)
  final _rng = Random();
  StreamSubscription? _sub;
  Timer? _tick, _bubbleTimer;
  late final AnimationController _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  double get _floor => _sh - _h - 34; // just above the navigation bar

  @override
  void initState() {
    super.initState();
    _init();
    _sub = FlutterOverlayWindow.overlayListener.listen(_onMessage);
    _tick = Timer.periodic(const Duration(seconds: 3), (_) => _idle());
  }

  Future<void> _init() async {
    try {
      final s = await FlutterOverlayWindow.getScreenSize();
      if (s.x > 100) _sw = s.x;
      if (s.y > 200) _sh = s.y;
      final p = await FlutterOverlayWindow.getOverlayPosition();
      _x = p.x;
      _y = p.y;
    } catch (_) {}
    _onFloor = _y >= _floor - 30;
    Future.delayed(const Duration(milliseconds: 2600), _idle); // wave hello, then settle
  }

  void _onMessage(dynamic e) {
    if (e is! Map) return;
    if (e['pose'] is String) {
      _told = e['pose'] as String;
      if (_told != 'idle') {
        _inAppSince = DateTime.now(); // talking with him wakes her
        _dozing = false;
      }
      _since = DateTime.now();
      _idle();
    }
    if (e['say'] is String) _say(e['say'] as String, ms: (e['ms'] as num?)?.toInt() ?? 6000);
    if (e['kind'] is String) {
      final spot = e['spot'];
      _appChanged(e['kind'] as String, pkg: e['pkg'] as String? ?? '', saved: spot is Map ? Offset((spot['x'] as num).toDouble(), (spot['y'] as num).toDouble()) : null);
    }
    if (e['mood'] is Map) _mood(Map<String, dynamic>.from(e['mood'] as Map));
    if (e['reel'] is String) _reel(e['reel'] as String);
    if (e['point'] is Map) {
      final m = e['point'] as Map;
      _point((m['x'] as num).toDouble(), (m['y'] as num).toDouble());
    }
  }

  /* ---------- moving around ---------- */

  Future<void> _syncPosition() async {
    try {
      final p = await FlutterOverlayWindow.getOverlayPosition(); // Hiro may have dragged her
      _x = p.x;
      _y = p.y;
    } catch (_) {}
  }

  Offset _placedAt = Offset.zero; // where she last moved herself

  /// A spot in an app: always at the left or right side, never over the middle
  /// (where text and buttons are), and not too high or low.
  Offset _sideSpot(Offset p) {
    final right = p.dx + _w / 2 > _sw / 2;
    return Offset(right ? _sw - _w - 2 : 2.0, p.dy.clamp(_sh * 0.12, _sh * 0.62));
  }

  Future<void> _place(double x, double y) async {
    _x = x.clamp(0, max(0, _sw - (_bubbleOpen ? _bw : _w)));
    _y = y.clamp(0, max(0, _sh - (_bubbleOpen ? _bh : _h)));
    _placedAt = Offset(_x, _y);
    try {
      await FlutterOverlayWindow.moveOverlay(OverlayPosition(_x, _y));
    } catch (_) {}
  }

  /// Smoothly move her; `hop` adds a little jump arc.
  Future<void> _glide(double tx, double ty, {int ms = 700, double hop = 0, Curve curve = Curves.easeInOut}) async {
    _moving = true;
    final sx = _x, sy = _y;
    const step = 33;
    final n = max(1, ms ~/ step);
    for (var i = 1; i <= n; i++) {
      final t = curve.transform(i / n);
      final arc = hop * sin(pi * i / n);
      await _place(sx + (tx - sx) * t, sy + (ty - sy) * t - arc);
      await Future.delayed(const Duration(milliseconds: step));
    }
    _moving = false;
  }

  String _pkg = '';

  Future<void> _appChanged(String kind, {String pkg = '', Offset? saved}) async {
    final was = _kind, wasPkg = _pkg;
    _kind = kind;
    _pkg = pkg;
    _inAppSince = DateTime.now();
    _dozing = false;
    _nextPeek = DateTime.now().add(Duration(seconds: 60 + _rng.nextInt(60)));
    // Did Hiro move her in the app he just left? Then that's her spot there from now on.
    if (wasPkg.isNotEmpty && (was == 'video' || was == 'social' || was == 'other' || was == 'browser') && !_moving && !_bubbleOpen) {
      await _syncPosition();
      if ((Offset(_x, _y) - _placedAt).distance > 40) {
        final s = _sideSpot(Offset(_x, _y));
        // Never await shareData: the plugin never answers it, so awaiting hangs forever.
        unawaited(FlutterOverlayWindow.shareData({'spot': {'pkg': wasPkg, 'x': s.dx, 'y': s.dy}}));
      }
    }
    if (kind == 'private') {
      // Private app: she politely looks away (hides) until Hiro leaves it.
      try {
        await FlutterOverlayWindow.setOverlayVisible(visible: false);
      } catch (_) {}
      return;
    }
    if (was == 'private') {
      try {
        await FlutterOverlayWindow.setOverlayVisible(visible: true);
      } catch (_) {}
    }
    await _syncPosition();
    if (kind == 'home') {
      if (!_onFloor && !_onIcon) await _fall();
      return;
    }
    // An app is open: hop onto it. If Hiro once moved her in this app, she
    // goes back to that spot; otherwise she sits on the right edge, a third
    // of the way down (out of the way of most apps' top buttons and bottom bars).
    final side = saved == null ? null : _sideSpot(saved);
    final spot = side != null
        ? (x: side.dx, y: side.dy)
        : switch (kind) {
            'social' => (x: 2.0, y: _sh * 0.30), // reels: their buttons are on the right
            _ => (x: _sw - _w - 2, y: _sh * 0.34),
          };
    await _leap(spot.x, spot.y, height: 70);
    _onFloor = false;
    _onIcon = false;
    setState(() => _pose = 'sit');
  }

  /// The app under her vanished: she falls, lands, and complains.
  Future<void> _fall() async {
    setState(() => _pose = 'fall'); // dizzy, arms flailing
    _moving = true;
    var vy = 0.0;
    while (_y < _floor) {
      vy += 2.2; // gravity
      await _place(_x, min(_floor, _y + vy));
      await Future.delayed(const Duration(milliseconds: 30));
    }
    // a little bounce on landing
    await _glide(_x, _floor - 14, ms: 120, curve: Curves.easeOut);
    await _glide(_x, _floor, ms: 140, curve: Curves.easeIn);
    _moving = false;
    _onFloor = true;
    _onIcon = false;
    _nextAdventure = DateTime.now().add(const Duration(seconds: 7));
    setState(() => _pose = 'angry');
    _angryUntil = DateTime.now().add(const Duration(milliseconds: 3600));
    const angry = [
      "Why didn't you warn me?! 😤",
      'HIRO! The app disappeared under me!',
      'Ouch!! Warn me next time! 💢',
      'Humph! Who closes an app while I\'m sitting on it?!',
    ];
    _say(angry[_rng.nextInt(angry.length)], ms: 3500);
  }

  /// Safe perches on Hiro's vivo home screen (from his screenshots, as
  /// fractions of the screen so it fits any size). She's taller than the gap
  /// between icon rows, so she only perches where nothing is above her:
  /// the two dock folders (same on every page) and the top row of icons.
  static const _dock = [233 / 720, 489 / 720];
  static const _topRow = [105 / 720, 233 / 720, 489 / 720, 617 / 720];
  static const _iconRadius = 48 / 1544;

  List<Offset> get _iconSpots {
    Offset perch(double cx, double cy) => Offset(cx * _sw - _w / 2, (cy - _iconRadius) * _sh - _h + 18); // sitting on top of the icon
    return [
      for (final c in _dock) perch(c, 1400 / 1544),
      for (final c in _dock) perch(c, 1400 / 1544), // the dock is there on every page, so it's her favourite
      for (final c in _topRow) perch(c, 165 / 1544),
    ];
  }

  /// The home page may have changed under her (no icon there any more), so she
  /// doesn't stay on a top-row perch for long.
  DateTime _perchedAt = DateTime(2000);
  bool _onTopRow = false;

  bool _onIcon = false;
  DateTime _angryUntil = DateTime(2000);
  String _jump = ''; // crouch, air, land: a little squash and stretch

  /// A real jump: crouch, leap in an arc, land with a little squash. No wings.
  Future<void> _leap(double tx, double ty, {double height = 70}) async {
    setState(() {
      _pose = 'stand';
      _jump = 'crouch';
    });
    await Future.delayed(const Duration(milliseconds: 170));
    setState(() => _jump = 'air');
    final dist = (Offset(_x, _y) - Offset(tx, ty)).distance;
    await _glide(tx, ty, ms: (dist * 2.4).clamp(450, 1300).toInt(), hop: height + dist * 0.12, curve: Curves.easeInOut);
    setState(() => _jump = 'land');
    await Future.delayed(const Duration(milliseconds: 140));
    setState(() => _jump = '');
  }
  DateTime _nextAdventure = DateTime.now().add(const Duration(seconds: 8));

  /// On the home screen she has little adventures: walks along the bottom,
  /// flies up to an app icon and sits on it, hops to another, floats down.
  Future<void> _adventure() async {
    if (_moving || _bubbleOpen || _kind != 'home' || _told != 'idle') return;
    if (DateTime.now().isBefore(_nextAdventure)) return;
    _nextAdventure = DateTime.now().add(Duration(seconds: 10 + _rng.nextInt(16)));
    final roll = _rng.nextInt(10);
    final longOnTop = _onIcon && _onTopRow && DateTime.now().difference(_perchedAt).inSeconds > 25;
    if (_onIcon && (roll < 3 || longOnTop)) {
      // float down to the floor
      await _leap(_x + (_rng.nextBool() ? 40 : -40), _floor, height: 30);
      _onIcon = false;
      _onFloor = true;
      setState(() => _pose = 'stand');
    } else if (roll < 7) {
      // fly to an app icon and sit on it
      final spot = _iconSpots[_rng.nextInt(_iconSpots.length)];
      await _leap(spot.dx, spot.dy, height: 50 + _rng.nextDouble() * 50);
      _onIcon = true;
      _onTopRow = spot.dy < _sh * 0.3;
      _perchedAt = DateTime.now();
      _onFloor = false;
      setState(() => _pose = 'sit');
      if (_rng.nextInt(4) == 0) {
        const lines = ['This one looks comfy~', 'Ooh, nice view from up here!', 'Can I sit here, Hiro? …I\'m sitting anyway.', 'Hehe, guess which app I\'m on 🎵'];
        _say(lines[_rng.nextInt(lines.length)], ms: 3000);
      }
    } else if (_onFloor) {
      await _stroll(force: true);
    }
  }

  /// Now and then on the home screen she strolls along the bottom.
  Future<void> _stroll({bool force = false}) async {
    if (_moving || _bubbleOpen || !_onFloor || _kind != 'home') return;
    if (!force) return;
    final target = 8 + _rng.nextDouble() * max(10, _sw - _w - 16);
    setState(() => _pose = 'stand');
    final dist = (target - _x).abs();
    await _glide(target, _floor, ms: (dist * 14).clamp(600, 4000).toInt(), curve: Curves.linear);
  }

  /* ---------- reels: she pushes the video for Hiro ---------- */
  bool _pushing = false;

  Future<void> _reel(String kind) async {
    _inAppSince = DateTime.now();
    _dozing = false;
    if (_pushing) return;
    _pushing = true;
    if (_bubbleOpen) await _closeBubble();
    await _syncPosition();
    _backHome?.cancel();
    final home = _pointHome ?? Offset(_x, _y);
    _pointHome = null;
    try {
      // Touches go through her while she works, so the swipe reaches the video.
      await FlutterOverlayWindow.updateFlag(OverlayFlag.clickThrough);
    } catch (_) {}
    final cx = _sw / 2 - _w / 2;
    if (kind == 'next' || kind == 'back') {
      final low = _sh * 0.6, high = _sh * 0.22;
      await _leap(cx, kind == 'next' ? low : high, height: 40);
      setState(() => _pose = 'push');
      // She shoves the reel: up for next, down for back (the real swipe happens now).
      await _glide(cx, kind == 'next' ? high : low, ms: 300, curve: Curves.easeOut);
      setState(() => _pose = 'wave');
      await Future.delayed(const Duration(milliseconds: 250));
    } else {
      await _leap(cx, _sh * 0.5, height: 30);
      setState(() => _pose = kind == 'like' ? 'dance' : 'sit');
      await Future.delayed(const Duration(milliseconds: 500));
    }
    await _leap(home.dx, home.dy, height: 50);
    try {
      await FlutterOverlayWindow.updateFlag(OverlayFlag.defaultFlag);
    } catch (_) {}
    _pushing = false;
    if (kind == 'like') _say('💙', ms: 1200);
    _idle();
  }

  /* ---------- pressing buttons for him ---------- */

  Offset? _pointHome; // where she sat before she ran to a button
  Timer? _backHome;
  Offset? _ripple; // where her press shows, inside her window
  int _rippleId = 0;
  bool _pointing = false;

  /// Tells the main app she's at the button, so the real press happens now.
  void _there() => unawaited(FlutterOverlayWindow.shareData({'there': true}).catchError((_) => null));

  /// She hops to the button at ([px], [py]) (screen dp), reaches up and
  /// presses it (a little ripple shows where), then waits a moment there in
  /// case there's a next step, and hops back to her spot.
  Future<void> _point(double px, double py) async {
    _inAppSince = DateTime.now();
    _dozing = false;
    if (_kind == 'private' || _hiding || _pushing || _pointing) return _there();
    _pointing = true;
    _backHome?.cancel();
    try {
      if (_bubbleOpen) await _closeBubble();
      await _syncPosition();
      _pointHome ??= Offset(_x, _y);
      try {
        // Touches go through her, so she never covers what she presses.
        await FlutterOverlayWindow.updateFlag(OverlayFlag.clickThrough);
      } catch (_) {}
      // The button sits just above her hands (top middle of her window); for
      // buttons along the bottom (tab bars) she stands on them instead.
      final tx = px - _w / 2, ty = py + _h - 14 > _sh - 20 ? py - _h + 14 : py - 14;
      if ((Offset(_x, _y) - Offset(tx, ty)).distance > 8) await _leap(tx, ty, height: 30);
      await _syncPosition(); // near the top Android keeps her below the status bar
      setState(() {
        _pose = 'push';
        _ripple = Offset((px - _x).clamp(10, _w - 10), (py - _y).clamp(10, _h - 10));
        _rippleId++;
      });
      _there();
      await Future.delayed(const Duration(milliseconds: 450));
      if (mounted) setState(() => _pose = 'wave');
    } finally {
      _pointing = false;
    }
    _backHome = Timer(const Duration(milliseconds: 2600), _goBack);
  }

  Future<void> _goBack() async {
    final h = _pointHome;
    _pointHome = null;
    if (mounted) setState(() => _ripple = null);
    if (h != null && !_pushing && !_pointing) await _leap(h.dx, h.dy, height: 50);
    try {
      await FlutterOverlayWindow.updateFlag(OverlayFlag.defaultFlag);
    } catch (_) {}
    _idle();
  }

  /* ---------- speech bubble ---------- */

  Offset? _beforeBubble, _bubbleAt; // where she sat, and where the bubble window ended up

  Future<void> _say(String text, {int ms = 6000}) async {
    _bubbleTimer?.cancel();
    if (!_bubbleOpen) {
      await _syncPosition();
      _beforeBubble = Offset(_x, _y);
      // grow the window around her (her feet stay where they are)
      final nx = _x - (_bw - _w) / 2, ny = _y - (_bh - _h);
      _bubbleOpen = true;
      try {
        await FlutterOverlayWindow.updateOverlay(x: nx.round(), y: ny.round(), width: _bw.round(), height: _bh.round(), enableDrag: true);
        _x = nx;
        _y = ny;
      } catch (_) {}
      await _syncPosition(); // near the edge Android moves the wide window inwards
      _bubbleAt = Offset(_x, _y);
    }
    setState(() => _bubble = text);
    _bubbleTimer = Timer(Duration(milliseconds: ms), _closeBubble);
  }

  Future<void> _closeBubble() async {
    if (!_bubbleOpen) return;
    setState(() => _bubble = '');
    await _syncPosition();
    var nx = _x + (_bw - _w) / 2, ny = _y + (_bh - _h);
    // Not dragged while talking? Back to exactly where she sat (no creeping
    // towards the middle of the screen each time she talks).
    if (_beforeBubble != null && _bubbleAt != null && (Offset(_x, _y) - _bubbleAt!).distance < 14) {
      nx = _beforeBubble!.dx;
      ny = _beforeBubble!.dy;
    }
    _beforeBubble = _bubbleAt = null;
    _bubbleOpen = false;
    try {
      await FlutterOverlayWindow.updateOverlay(x: nx.round(), y: ny.round(), width: _w.round(), height: _h.round(), enableDrag: true);
      _x = nx;
      _y = ny;
    } catch (_) {}
  }

  /* ---------- moods ---------- */
  bool _dancing = false, _charging = false;
  int _lastBatteryWarn = 101;
  DateTime _lastCold = DateTime(2000), _lastYawn = DateTime(2000);
  Timer? _danceTimer;

  void _mood(Map<String, dynamic> m) {
    final level = (m['battery'] as num?)?.toInt() ?? -1;
    final charging = m['charging'] == true;
    final music = m['music'] == true;
    final temp = (m['temp'] as num?)?.toInt() ?? 99;
    final hour = (m['hour'] as num?)?.toInt() ?? 12;
    final outfit = m['outfit'] is String ? m['outfit'] as String : _outfit;
    _weather = m['weather'] is String ? m['weather'] as String : _weather;
    _temp = temp;
    if (outfit != _outfit && mounted) setState(() => _outfit = outfit);
    // Battery: hungry when low, happy when she gets "fed".
    if (charging && !_charging) {
      _say(const ['Mmm, yummy power~ ⚡', 'Charging! Thank you, Hiro 💜', 'Nom nom nom… electricity 🔋'][_rng.nextInt(3)], ms: 3500);
    } else if (!charging && level >= 0 && level <= 20 && level <= _lastBatteryWarn - 5) {
      _lastBatteryWarn = level;
      _say(level <= 10 ? "I'm SO hungry… $level%… charge me before I faint! 🔋😵" : "I'm getting hungry… $level% left. Charge me soon? 🔋", ms: 5000);
    }
    if (charging) _lastBatteryWarn = 101;
    _charging = charging;
    // Music: she dances.
    if (music != _dancing) {
      _dancing = music;
      _danceTimer?.cancel();
      if (music) {
        if (_rng.nextInt(2) == 0) _say(const ['Ooh, music! 🎵', 'I love this one~ 💃', 'Dance time! 🎶'][_rng.nextInt(3)], ms: 2500);
        _danceTimer = Timer.periodic(const Duration(milliseconds: 420), (_) {
          if (!mounted || _moving || _told != 'idle') return;
          if (_pose != 'dance') setState(() => _pose = 'dance');
        });
      } else {
        if (_pose == 'dance') setState(() => _pose = _onFloor ? 'stand' : 'sit');
        _idle();
      }
    }
    // Cold weather: a shiver now and then.
    if (temp <= 5 && DateTime.now().difference(_lastCold).inHours >= 3) {
      _lastCold = DateTime.now();
      _say('Brr… only $temp° in ${m['city'] ?? 'town'} 🥶 Wear something warm, Hiro!', ms: 4000);
    }
    // Late night: sleepy yawns.
    if ((hour >= 22 || hour < 1) && DateTime.now().difference(_lastYawn).inMinutes >= 45 && _told == 'idle') {
      _lastYawn = DateTime.now();
      _say(const ['*yawn*… it\'s getting late, Hiro… 😪', 'So sleepy… bed soon? 🌙'][_rng.nextInt(2)], ms: 3500);
    }
  }

  /* ---------- pose ---------- */

  void _idle() {
    if (!mounted || _moving || _pushing || _pointing || _pointHome != null || (_dancing && _told == 'idle')) return;
    if (DateTime.now().isBefore(_angryUntil)) return;
    final quiet = DateTime.now().difference(_since).inSeconds;
    final p = switch (_told) {
      'listen' => 'listen',
      'think' => 'think',
      'talk' => 'wave',
      'sleep' => 'sleep',
      _ => _onFloor ? (quiet > 25 ? 'sit' : 'stand') : 'sit',
    };
    if (_told == 'idle' && _appLife()) return;
    if (p != _pose && !(_pose == 'wave' && quiet < 3 && _told == 'idle')) setState(() => _pose = p);
    if (_told == 'idle') _adventure();
  }

  /* ---------- in his apps: she lives there quietly ---------- */
  DateTime _inAppSince = DateTime.now();
  DateTime _nextPeek = DateTime.now().add(const Duration(seconds: 90));
  bool _dozing = false;

  /// While he stays in one app she sits with him: now and then a little look
  /// around (a small hop and wave), and after a while in the same app she
  /// dozes off on her spot until he moves on. True when she set her pose.
  bool _appLife() {
    if (!const ['other', 'video', 'social', 'browser'].contains(_kind) || _moving || _bubbleOpen || _dancing) {
      _dozing = false;
      return false;
    }
    final now = DateTime.now();
    if (now.difference(_inAppSince) > const Duration(minutes: 4)) {
      if (!_dozing) {
        _dozing = true;
        if (_rng.nextInt(3) == 0) _say(const ['*yawn*… 💤', 'I\'ll just rest my eyes… 😴', 'zzz…'][_rng.nextInt(3)], ms: 2200);
      }
      if (_pose != 'sleep') setState(() => _pose = 'sleep');
      return true;
    }
    if (now.isAfter(_nextPeek)) {
      _nextPeek = now.add(Duration(seconds: 70 + _rng.nextInt(70)));
      unawaited(() async {
        setState(() => _pose = 'wave');
        await _glide(_x, _y - 18, ms: 160, curve: Curves.easeOut);
        await _glide(_x, _y + 18, ms: 180, curve: Curves.easeIn);
      }());
      return true;
    }
    return false;
  }

  /* ---------- long press: hide ---------- */
  Timer? _press;
  Offset? _pressAt;
  bool _hiding = false;

  Future<void> _pressStart() async {
    _press?.cancel();
    _pressAt = null;
    try {
      final p = await FlutterOverlayWindow.getOverlayPosition();
      _pressAt = Offset(p.x, p.y);
    } catch (_) {}
    _press = Timer(const Duration(milliseconds: 700), () async {
      // Dragged her somewhere? That's moving her, not hiding her.
      try {
        final p = await FlutterOverlayWindow.getOverlayPosition();
        if (_pressAt != null && (Offset(p.x, p.y) - _pressAt!).distance > 24) return;
      } catch (_) {}
      await _hide();
    });
  }

  void _pressEnd() {
    _press?.cancel();
    _press = null;
  }

  Future<void> _hide() async {
    if (_hiding) return;
    _hiding = true;
    _press?.cancel();
    // Tell the app (don't wait: the plugin never replies to shareData), then go.
    unawaited(FlutterOverlayWindow.shareData({'hidden': true}).catchError((_) => null));
    try {
      await FlutterOverlayWindow.closeOverlay().timeout(const Duration(seconds: 3));
    } catch (_) {}
    _hiding = false;
  }

  @override
  void dispose() {
    _press?.cancel();
    _sub?.cancel();
    _tick?.cancel();
    _bubbleTimer?.cancel();
    _danceTimer?.cancel();
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final busy = _pose == 'listen' || _pose == 'think' || _pose == 'wave';
    final her = Listener(
      // Long press (held still 0.7 s) hides her. Counted from the finger itself,
      // because dragging her window can swallow the normal long-press.
      onPointerDown: (_) => _pressStart(),
      onPointerUp: (_) => _pressEnd(),
      onPointerCancel: (_) => _pressEnd(),
      child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (!_hiding) FlutterOverlayWindow.shareData({'tap': true});
      },
      onLongPress: _hide,
      child: SizedBox(
        width: _w,
        height: _h,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: AnimatedBuilder(
          animation: _bob,
          builder: (_, child) {
            final t = _bob.value * 2 * pi;
            final walking = _moving && _onFloor;
            final dy = _pose == 'sleep' || _pose == 'angry' ? 0.0 : -(sin(walking || _dancing ? t * 3 : t).abs()) * (walking ? 6 : _dancing ? 9 : busy ? 5 : 2.5);
            final sc = _pose == 'sleep' ? 1 + 0.02 * sin(t / 2) : 1.0;
            final (sx, sy) = switch (_jump) {
              'crouch' => (1.08, 0.86),
              'air' => (0.94, 1.08),
              'land' => (1.1, 0.88),
              _ => (1.0, 1.0),
            };
            return Transform.translate(
              offset: Offset(0, _jump.isEmpty ? dy : 0),
              child: Transform.rotate(
                angle: _dancing ? 0.12 * sin(t * 1.5) : _pose == 'angry' ? 0.05 * sin(t * 9) : 0,
                alignment: Alignment.bottomCenter,
                child: Transform(
                  alignment: Alignment.bottomCenter,
                  transform: Matrix4.diagonal3Values(sc * sx, sc * sy, 1),
                  child: child,
                ),
              ),
            );
          },
          child: Stack(alignment: Alignment.bottomCenter, children: [
            Positioned(
              bottom: 0,
              child: Container(
                width: 46,
                height: 9,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const RadialGradient(colors: [Color(0x66000000), Colors.transparent])),
              ),
            ),
            if (_pose == 'listen' && _told == 'listen')
              Container(
                width: 70,
                height: 70,
                margin: const EdgeInsets.only(bottom: 40),
                decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x996EA8FF), blurRadius: 30, spreadRadius: 6)]),
              ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: Image.asset(_asset(), key: ValueKey(_asset()), height: 128, width: _w, fit: BoxFit.contain, gaplessPlayback: true),
            ),
            if (_pose == 'sleep')
              const Positioned(top: 4, right: 10, child: Text('z z', style: TextStyle(color: Color(0xFFD9C8FF), fontWeight: FontWeight.w700, fontSize: 14))),
          ]),
          )),
          if (_ripple != null)
            Positioned(
              left: _ripple!.dx - 24,
              top: _ripple!.dy - 24,
              child: IgnorePointer(child: _PressRipple(key: ValueKey(_rippleId))),
            ),
        ]),
      ),
    ));
    if (!_bubbleOpen) return her;
    return SizedBox(
      width: _bw,
      height: _bh,
      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
        AnimatedOpacity(
          opacity: _bubble.isEmpty ? 0 : 1,
          duration: const Duration(milliseconds: 200),
          child: Container(
            constraints: const BoxConstraints(maxWidth: _bw - 8),
            margin: const EdgeInsets.only(bottom: 2),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xF0181226),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF6EA8FF)),
              boxShadow: const [BoxShadow(color: Color(0x666EA8FF), blurRadius: 12)],
            ),
            child: Text(_bubble, maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.3, decoration: TextDecoration.none)),
          ),
        ),
        her,
      ]),
    );
  }
}

/// The ring that shows where tiny Yura pressed: it grows and fades.
class _PressRipple extends StatelessWidget {
  const _PressRipple({super.key});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 650),
        builder: (_, t, _) => SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Opacity(
              opacity: (1 - t).clamp(0, 1),
              child: Container(
                width: 14 + 34 * t,
                height: 14 + 34 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color.fromRGBO(110, 168, 255, 0.35 * (1 - t)),
                  border: Border.all(color: const Color(0xFF6EA8FF), width: 3),
                ),
              ),
            ),
          ),
        ),
      );
}
