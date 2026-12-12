// Big Yura: one full-screen picture of her day, with no words and no buttons on her.
// Layers, back to front:
//   her room, lit for the time, the weather and the season (real sunrise and
//   sunset), with the sky in its windows: night, sunset glow or grey
//   rain / snow / petals / leaves, only outside the windows
//   her lamp's warm glow at night, a sunbeam on clear days
//   Yura cut out of the picture
//   her talking mouth (on the kitchen close-up, while she speaks)
//   (no signs: her pose shows listening, thinking and answering)
//   a short moving clip on top, when one exists for the change of pose
import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../app_state.dart';
import '../core/room_light.dart';
import '../core/scenes.dart';
import '../core/occasions.dart';
import 'festive.dart';
import 'scene.dart';

class YuraView extends StatefulWidget {
  final YuraState s;
  const YuraView({super.key, required this.s});
  @override
  State<YuraView> createState() => _YuraViewState();
}

class _YuraViewState extends State<YuraView> with TickerProviderStateMixin {
  YuraState get s => widget.s;
  final _rng = Random();
  String? _mouth; // small | open | null (closed)
  Timer? _mouthTimer, _tick;
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))..repeat(reverse: true);

  // Moving clips between poses. The clip plays over the still pictures; when
  // it ends (or the pose changes again) it fades away to the new still.
  final _clips = <String, VideoPlayerController>{};
  String? _lastId, _playing, _clipFrom, _clipTo;
  YuraClip? _clip;
  bool _clipShown = false;
  Timer? _settleTimer;
  // At the end the video slides onto the still picture's framing, so the fade
  // away cannot be seen.
  late final AnimationController _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {}); // her day moves on
    });
  }

  /// The clip for a change of pose, if there is one.
  static YuraClip? clipFor(String from, String to) => yuraClips['$from>$to'];

  Future<VideoPlayerController?> _load(String asset) async {
    final have = _clips[asset];
    if (have != null) return have;
    final c = VideoPlayerController.asset(asset, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    _clips[asset] = c;
    try {
      await c.initialize();
      await c.setVolume(0);
      c.addListener(() {
        final v = c.value;
        if (_playing == asset && v.isInitialized && !v.isPlaying && v.position >= v.duration - const Duration(milliseconds: 80)) _stopClip();
      });
      return c;
    } catch (_) {
      _clips.remove(asset); // no clip: the plain fade is used
      c.dispose();
      return null;
    }
  }

  void _poseChanged(String from, String to) {
    final clip = clipFor(from, to);
    if (clip == null) {
      _stopClip();
      return;
    }
    final asset = clip.asset;
    _load(asset).then((c) async {
      if (c == null || !mounted || s.sceneNow != to) return;
      await c.seekTo(Duration.zero);
      await c.play();
      if (!mounted) return;
      _settle.value = 0;
      _settleTimer?.cancel();
      final left = c.value.duration - _settle.duration! - const Duration(milliseconds: 60);
      _settleTimer = Timer(left.isNegative ? Duration.zero : left, () {
        if (mounted && _playing == asset) _settle.forward();
      });
      setState(() {
        _playing = asset;
        _clip = clip;
        _clipFrom = from;
        _clipTo = to;
        _clipShown = true;
      });
    });
  }

  /// Where a 9:16 cut of picture [p] lands on a screen of [size], when the
  /// picture is placed like every other layer (cover, head kept in view).
  static Rect _cutRect(YuraPic p, Size size, YuraClip c, double ratio) {
    final k = max(size.width / p.w, size.height / p.h);
    final ox = (size.width - p.w * k) / 2;
    final oy = (size.height - p.h * k) * (1 - 0.35) / 2;
    var cw = p.w, ch = p.h;
    if (p.w / p.h > ratio) {
      cw = p.h * ratio;
    } else {
      ch = p.w / ratio;
    }
    return Rect.fromLTWH(ox + (p.w - cw) * c.cx * k, oy + (p.h - ch) * c.cy * k, cw * k, ch * k);
  }

  /// Where a talking loop goes: a full 9:16 cut, or exactly its [YuraLoop.part].
  static Rect _loopRect(YuraPic p, Size size, YuraLoop l, double ratio) {
    final part = l.part;
    if (part == null) return _cutRect(p, size, const YuraClip(''), ratio);
    final k = max(size.width / p.w, size.height / p.h);
    final ox = (size.width - p.w * k) / 2;
    final oy = (size.height - p.h * k) * (1 - 0.35) / 2;
    return Rect.fromLTWH(ox + part[0] * p.w * k, oy + part[1] * p.h * k, part[2] * p.w * k, part[3] * p.h * k);
  }

  /// Soft sides and bottom, so a part-of-the-picture loop has no hard edge.
  static Widget _feathered(Widget child) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (r) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Colors.white, Colors.white, Colors.transparent],
      stops: [0, 0.86, 1],
    ).createShader(r),
    child: ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) =>
          const LinearGradient(colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent], stops: [0, 0.06, 0.94, 1]).createShader(r),
      child: child,
    ),
  );

  void _stopClip() {
    _settleTimer?.cancel();
    if (!_clipShown || !mounted) return;
    setState(() => _clipShown = false); // fade away, then stop
    final was = _playing;
    Future.delayed(const Duration(milliseconds: 350), () {
      if (_clipShown || was == null) return;
      _clips[was]?.pause();
      if (mounted) setState(() => _playing = null);
    });
  }

  // A talking loop: plays over her still picture while she speaks.
  VideoPlayerController? _loop;
  String? _loopAsset;
  bool _loopOn = false;

  void _syncLoop(String id, bool want) {
    final asset = yuraLoops[id]?.asset;
    if (want && asset != null) {
      if (_loopAsset != asset) {
        final old = _loop;
        _loop = VideoPlayerController.asset(asset, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
        _loopAsset = asset;
        old?.dispose();
        _loop!
            .initialize()
            .then((_) async {
              await _loop?.setVolume(0);
              await _loop?.setLooping(true);
              if (mounted) setState(() {});
            })
            .catchError((_) {});
      }
      final c = _loop!;
      if (c.value.isInitialized && !_loopOn) {
        _loopOn = true;
        c.seekTo(Duration.zero).then((_) => c.play());
      }
    } else if (_loopOn) {
      _loopOn = false;
      final c = _loop;
      Future.delayed(const Duration(milliseconds: 300), () {
        if (!_loopOn) c?.pause();
      });
    }
  }

  @override
  void dispose() {
    _loop?.dispose();
    for (final c in _clips.values) {
      c.dispose();
    }
    _settleTimer?.cancel();
    _settle.dispose();
    _mouthTimer?.cancel();
    _tick?.cancel();
    _breath.dispose();
    super.dispose();
  }

  void _syncMouth(bool talking) {
    if (talking && _mouthTimer == null) {
      const shapes = ['small', 'open', null, 'open', 'small', null, 'small'];
      _mouthTimer = Timer.periodic(const Duration(milliseconds: 115), (_) {
        if (mounted) setState(() => _mouth = shapes[_rng.nextInt(shapes.length)]);
      });
    } else if (!talking && _mouthTimer != null) {
      _mouthTimer!.cancel();
      _mouthTimer = null;
      _mouth = null;
    }
  }

  /// Cross-fading scenes always fill the whole screen.
  static Widget _fill(Widget? current, List<Widget> previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]);

  /// The same "cover" placement for every layer, so they line up exactly.
  Widget _fit(YuraPic p, Widget child) => ClipRect(
    child: FittedBox(
      fit: BoxFit.cover,
      alignment: const Alignment(0, -0.35), // keep her head in view
      child: SizedBox(width: p.w, height: p.h, child: child),
    ),
  );

  // Modulate keeps see-through parts see-through (multiply filled them with the
  // colour: a pale sheet over her whole room).
  Widget _tinted(Widget child, Color c) =>
      c == const Color(0xFFFFFFFF) ? child : ColorFiltered(colorFilter: ColorFilter.mode(c, BlendMode.modulate), child: child);

  /// The window shapes of picture [id], filled with one colour.
  Widget _windowGlass(String id, Color c) => Positioned.fill(
    child: Image.asset('assets/yura/win_$id.png', fit: BoxFit.fill, color: c, colorBlendMode: BlendMode.srcIn, gaplessPlayback: true),
  );

  /// A light wash of the season over the view outside: cool white winter,
  /// green summer, golden autumn, pink spring.
  static Color _seasonGlass(String season) => switch (season) {
    'winter' => const Color(0x33EAF2FF),
    'summer' => const Color(0x2E9ED67A),
    'autumn' => const Color(0x33FFA94D),
    'spring' => const Color(0x2EFFB7D0),
    _ => const Color(0x00000000),
  };

  /// The windows of picture [p] on the screen (placed like every layer).
  static List<Rect> _windowsOnScreen(String id, YuraPic p, Size size) {
    final k = max(size.width / p.w, size.height / p.h);
    final ox = (size.width - p.w * k) / 2;
    final oy = (size.height - p.h * k) * (1 - 0.35) / 2;
    return [
      for (final r in yuraWindows[id] ?? const <List<double>>[])
        Rect.fromLTRB(ox + r[0] * p.w * k, oy + r[1] * p.h * k, ox + r[2] * p.w * k, oy + r[3] * p.h * k),
    ];
  }

  /// The sun comes in from the side the windows are on.
  static Alignment _sunFrom(String id) {
    final w = yuraWindows[id];
    if (w == null || w.isEmpty) return Alignment.topCenter;
    final x = w.map((r) => (r[0] + r[2]) / 2).reduce((a, b) => a + b) / w.length;
    return Alignment(
      x > 0.6
          ? 1
          : x < 0.4
          ? -1
          : 0,
      -1,
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final id = s.sceneNow;
    final p = yuraPics[id]!;
    final talking = s.speaking && p.mouth;
    _syncMouth(talking);
    if (_lastId != id) {
      final from = _lastId;
      _lastId = id;
      if (from != null) WidgetsBinding.instance.addPostFrameCallback((_) => _poseChanged(from, id));
    }
    final clip = _playing == null ? null : _clips[_playing];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncLoop(id, s.speaking && _playing == null);
    });
    final loop = _loop != null && _loopAsset == yuraLoops[id]?.asset && (_loop!.value.isInitialized) ? _loop : null;
    final when = s.testTime == 'night'
        ? DateTime(now.year, now.month, now.day, 22)
        : s.testTime == 'day'
        ? DateTime(now.year, now.month, now.day, 12)
        : now;
    final weather = s.weatherKind;
    final rl = roomLight(when, weather: weather, season: s.season, ownLight: p.ownLight, lightsOff: s.sleeping);
    final hasWindows = yuraWindows.containsKey(id);
    final fest = s.testFestive.isNotEmpty
        ? (kind: s.testFestive, name: '')
        : s.settings.festive && !s.sleeping
        ? festiveOn(when, birthday: s.settings.birthday)
        : null;
    final bang = fest != null && (fireworksAt(when) || s.testFestive == 'newyear');
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        return Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0xFF0B1020)),
            // 1. Her room, and the sky in its windows
            AnimatedSwitcher(
              layoutBuilder: _fill,
              duration: const Duration(milliseconds: 900),
              child: KeyedSubtree(
                key: ValueKey('bg$id'),
                child: _fit(
                  p,
                  Stack(
                    children: [
                      Positioned.fill(child: _tinted(Image.asset(p.asset, fit: BoxFit.fill, gaplessPlayback: true), rl.room)),
                      // Her own window view, tinted for the time, weather and season.
                      if (hasWindows) ...[
                        if (rl.night < 0.9) _windowGlass(id, _seasonGlass(s.season).withValues(alpha: _seasonGlass(s.season).a * (1 - rl.night))),
                        if (!p.ownLight && rl.night > 0.02) _windowGlass(id, const Color(0xFF0A1433).withValues(alpha: 0.82 * rl.night)),
                        if (rl.golden > 0.02) _windowGlass(id, const Color(0xFFFF9A5A).withValues(alpha: 0.4 * rl.golden)),
                        if (rl.grey > 0.02) _windowGlass(id, const Color(0xFF7D8799).withValues(alpha: 0.5 * rl.grey)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            // 2. Weather and season, only outside the windows
            if (s.settings.fx != 'off' && hasWindows)
              WeatherFx(
                key: ValueKey('fx$id$weather${s.season}${rl.night > 0.5}${s.settings.fx}${size.width.round()}x${size.height.round()}'),
                kind: weather,
                season: s.season,
                night: rl.night > 0.5,
                windows: _windowsOnScreen(id, p, size),
                light: s.settings.fx == 'light',
                size: size,
              ),
            // Special days: snow, kites or fireworks outside her window
            if (fest != null && hasWindows && (bang || fest.kind == 'christmas' || fest.kind == 'dashain'))
              FestiveFx(
                key: ValueKey('fo$id${fest.kind}$bang${size.width.round()}x${size.height.round()}'),
                kind: fest.kind,
                outside: true,
                fireworks: bang,
                windows: _windowsOnScreen(id, p, size),
                light: s.settings.fx == 'light',
                size: size,
              ),
            // Her lamp at night (and on grey days), a sunbeam on clear days, darker corners at night.
            IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (rl.lamp > 0.02)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.15),
                          radius: 0.95,
                          colors: [
                            const Color(0xFFFFB870).withValues(alpha: 0.24 * rl.lamp),
                            const Color(0x00FFB870),
                          ],
                        ),
                      ),
                    ),
                  if (rl.sun > 0.05)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: _sunFrom(id),
                          end: -_sunFrom(id),
                          stops: const [0, 0.55],
                          colors: [
                            const Color(0xFFFFF1D0).withValues(alpha: (hasWindows ? 0.26 : 0.14) * rl.sun),
                            const Color(0x00FFF1D0),
                          ],
                        ),
                      ),
                    ),
                  if (rl.night > 0.05)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.2),
                          radius: 1.15,
                          stops: const [0.45, 1],
                          colors: [
                            const Color(0x0005070F),
                            const Color(0xFF05070F).withValues(alpha: 0.5 * rl.night),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // 3. Yura herself (breathing very softly), and 4. her talking mouth
            AnimatedSwitcher(
              layoutBuilder: _fill,
              duration: const Duration(milliseconds: 900),
              child: KeyedSubtree(
                key: ValueKey('me$id'),
                child: AnimatedBuilder(
                  animation: _breath,
                  builder: (_, child) =>
                      Transform.scale(scale: 1 + 0.004 * Curves.easeInOut.transform(_breath.value), alignment: Alignment.bottomCenter, child: child),
                  child: _fit(
                    p,
                    Stack(
                      children: [
                        Positioned.fill(child: _tinted(Image.asset(p.cut, fit: BoxFit.fill, gaplessPlayback: true), rl.person)),
                        if (p.mouth)
                          for (final m in const ['small', 'open'])
                            Positioned(
                              left: mouthBox.x,
                              top: mouthBox.y,
                              width: mouthBox.w,
                              height: mouthBox.h,
                              child: Opacity(
                                opacity: talking && _mouth == m ? 1 : 0,
                                child: _tinted(Image.asset('assets/yura/mouth_$m.webp', fit: BoxFit.fill, gaplessPlayback: true), rl.person),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // 4b. Talking loop: her hands and lips move while she speaks
            if (loop != null)
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _loopOn && _playing == null ? 1 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: ClipRect(
                    child: Stack(
                      children: [
                        Positioned.fromRect(
                          rect: _loopRect(p, size, yuraLoops[id]!, loop.value.aspectRatio),
                          child: yuraLoops[id]!.part == null ? _tinted(VideoPlayer(loop), rl.person) : _feathered(_tinted(VideoPlayer(loop), rl.person)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // 5. A moving clip between two poses (room and Yura are both in it)
            if (clip != null && clip.value.isInitialized && _clip != null)
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _clipShown ? 1 : 0,
                  duration: Duration(milliseconds: _clipShown ? 200 : 350),
                  child: AnimatedBuilder(
                    animation: _settle,
                    builder: (_, child) {
                      final ratio = clip.value.aspectRatio;
                      final a = yuraPics[_clipFrom], b = yuraPics[_clipTo];
                      if (a == null || b == null) return const SizedBox();
                      final r = Rect.lerp(_cutRect(a, size, _clip!, ratio), _cutRect(b, size, _clip!, ratio), Curves.easeInOut.transform(_settle.value))!;
                      return ClipRect(
                        child: Stack(
                          children: [Positioned.fromRect(rect: r, child: child!)],
                        ),
                      );
                    },
                    child: _tinted(VideoPlayer(clip), rl.person),
                  ),
                ),
              ),
            // Special days: lights, flags, confetti, balloons in front
            if (fest != null)
              FestiveFx(
                key: ValueKey('ff${fest.kind}${size.width.round()}x${size.height.round()}'),
                kind: fest.kind,
                outside: false,
                light: s.settings.fx == 'light',
                size: size,
              ),
            // A little darker at the very top and bottom, like a photo.
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, 0.1, 0.85, 1],
                    colors: [Color(0x66070A14), Colors.transparent, Colors.transparent, Color(0x55070A14)],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
