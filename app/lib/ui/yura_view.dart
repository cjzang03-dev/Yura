// Big Yura: one full-screen picture of her day, with no words and no buttons on her.
// Layers, back to front:
//   her room (lit for the time of day and the weather)
//   rain / snow / petals / leaves (behind her, never over her face)
//   Yura cut out of the picture
//   her talking mouth (on the kitchen close-up, while she speaks)
//   a soft glow at the bottom edge: blue = listening, purple = thinking
import 'dart:async';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/scenes.dart';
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
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {}); // her day moves on
    });
  }

  @override
  void dispose() {
    _mouthTimer?.cancel();
    _tick?.cancel();
    _pulse.dispose();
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

  /// Light of the day, and grey weather, as a colour wash on the room (and a
  /// lighter one on her, so she still looks lit).
  ColorFilter? _light(String light, String weather, {bool person = false}) {
    Color? c;
    var mode = BlendMode.multiply;
    switch (light) {
      case 'morning':
        c = const Color(0xFFFFF1DC);
      case 'evening':
        c = const Color(0xFFFFD2A8);
      case 'night':
        c = person ? const Color(0xFFB8C2E6) : const Color(0xFF7D8AC0);
    }
    if (const ['rain', 'storm', 'cloudy', 'fog'].contains(weather) && light != 'night') {
      c = Color.lerp(c ?? Colors.white, const Color(0xFFB9C0D0), person ? 0.35 : 0.6);
    }
    if (c == null) return null;
    return ColorFilter.mode(c, mode);
  }

  Widget _tinted(Widget child, ColorFilter? f) => f == null ? child : ColorFiltered(colorFilter: f, child: child);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final id = s.sceneNow;
    final p = yuraPics[id]!;
    final talking = s.speaking && p.mouth;
    _syncMouth(talking);
    final light0 = s.testTime == 'night' ? 'night' : s.testTime == 'day' ? 'noon' : lightOf(now);
    final light = p.ownLight ? 'noon' : light0; // night pictures are already drawn at night
    final weather = s.weatherKind;
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      return Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Color(0xFF0B1020)),
        // 1. Her room
        AnimatedSwitcher(
          layoutBuilder: _fill,
          duration: const Duration(milliseconds: 900),
          child: KeyedSubtree(
            key: ValueKey('bg$id$light$weather'),
            child: _fit(p, _tinted(Image.asset(p.asset, fit: BoxFit.fill, gaplessPlayback: true), _light(light, weather))),
          ),
        ),
        // 2. Weather and season, behind her
        if (s.settings.fx != 'off')
          WeatherFx(
            key: ValueKey('fx$weather${s.season}$light${s.settings.fx}${size.width.round()}'),
            kind: weather,
            season: s.season,
            night: light0 == 'night',
            window: null,
            light: s.settings.fx == 'light',
            size: size,
          ),
        // 3. Yura herself (breathing very softly), and 4. her talking mouth
        AnimatedSwitcher(
          layoutBuilder: _fill,
          duration: const Duration(milliseconds: 900),
          child: KeyedSubtree(
            key: ValueKey('me$id$light$weather'),
            child: AnimatedBuilder(
              animation: _breath,
              builder: (_, child) => Transform.scale(scale: 1 + 0.004 * Curves.easeInOut.transform(_breath.value), alignment: Alignment.bottomCenter, child: child),
              child: _fit(
                p,
                Stack(children: [
                  Positioned.fill(child: _tinted(Image.asset(p.cut, fit: BoxFit.fill, gaplessPlayback: true), _light(light, weather, person: true))),
                  if (p.mouth)
                    for (final m in const ['small', 'open'])
                      Positioned(
                        left: mouthBox.x,
                        top: mouthBox.y,
                        width: mouthBox.w,
                        height: mouthBox.h,
                        child: Opacity(
                          opacity: talking && _mouth == m ? 1 : 0,
                          child: _tinted(Image.asset('assets/yura/mouth_$m.webp', fit: BoxFit.fill, gaplessPlayback: true), _light(light, weather, person: true)),
                        ),
                      ),
                ]),
              ),
            ),
          ),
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
        // 5. The edge glow: listening (blue), thinking (purple, pulsing).
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (_, _) {
              final listening = s.listening, thinking = s.busy && !s.listening;
              final on = listening || thinking;
              final c = thinking ? const Color(0xFFC39BFF) : const Color(0xFF6EA8FF);
              final a = thinking ? 0.45 + 0.4 * _pulse.value : 0.6 + 0.25 * (s.hearLevel);
              return AnimatedOpacity(
                opacity: on ? 1 : 0,
                duration: const Duration(milliseconds: 350),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: 0.3,
                    widthFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment.bottomCenter,
                          radius: 1.15,
                          colors: [c.withValues(alpha: a), c.withValues(alpha: a * 0.35), c.withValues(alpha: 0)],
                          stops: const [0, 0.4, 0.75],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ]);
    });
  }
}
