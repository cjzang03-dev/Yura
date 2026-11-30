// Yura's world: her place (day/night), weather and season effects, the glow
// of her mode colour, and Yura herself (breathing, blinking, talking).
import 'dart:async';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/world.dart';

class Scene extends StatelessWidget {
  final YuraState s;
  final double avatarX; // 0..1 across the scene
  final double lift; // raise Yura (pixels), e.g. above the voice buttons
  const Scene({super.key, required this.s, required this.avatarX, this.lift = 0});

  @override
  Widget build(BuildContext context) {
    final p = places[s.place]!;
    final pic = p.picture(s.time);
    final tint = const {
      'cloudy': Color(0x382D2D46), 'rain': Color(0x52141E37), 'storm': Color(0x6B0A0F28),
      'fog': Color(0x1FAAAABE), 'snow': Color(0x14C8D7FF),
    }[s.weatherKind];
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      return Stack(fit: StackFit.expand, children: [
        // The place, fading softly when she moves or day turns to night.
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 1200),
          child: _PlaceImage(key: ValueKey(pic.asset + pic.darken.toString()), asset: pic.asset, darken: pic.darken),
        ),
        if (tint != null) AnimatedContainer(duration: const Duration(seconds: 2), color: tint),
        if (s.settings.fx != 'off')
          WeatherFx(
            key: ValueKey('${s.place}-${s.weatherKind}-${s.season}-${s.time}-${s.settings.fx}'),
            kind: s.weatherKind,
            season: s.season,
            night: s.time == 'night',
            window: p.window,
            light: s.settings.fx == 'light',
            size: size,
          ),
        // Her mode colour lights the room.
        IgnorePointer(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 800),
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(avatarX * 2 - 1, 0.4),
                radius: 0.9,
                colors: [s.glow.withValues(alpha: 0.30), Colors.transparent],
              ),
              backgroundBlendMode: BlendMode.screen,
            ),
          ),
        ),
        // Darker top and bottom so text stays readable.
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.25, 0.62, 1],
                colors: [Color(0x55070610), Colors.transparent, Colors.transparent, Color(0xC0070610)],
              ),
            ),
          ),
        ),
        Avatar(s: s, avatarX: avatarX, height: size.height * 0.86 - lift, width: size.width, lift: lift),
      ]);
    });
  }
}

class _PlaceImage extends StatelessWidget {
  final String asset;
  final bool darken;
  const _PlaceImage({super.key, required this.asset, required this.darken});
  @override
  Widget build(BuildContext context) {
    final img = Image.asset(asset, fit: BoxFit.cover, width: double.infinity, height: double.infinity, gaplessPlayback: true);
    if (!darken) return img;
    // A day picture used at night: darker and bluer, lanterns still glow a bit.
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        0.36, 0, 0, 0, 0, //
        0, 0.38, 0, 0, 0,
        0, 0, 0.52, 0, 6,
        0, 0, 0, 1, 0,
      ]),
      child: img,
    );
  }
}

/* ---------------- Yura herself ---------------- */
class Avatar extends StatefulWidget {
  final YuraState s;
  final double avatarX, height, width, lift;
  const Avatar({super.key, required this.s, required this.avatarX, required this.height, required this.width, this.lift = 0});
  @override
  State<Avatar> createState() => _AvatarState();
}

class _AvatarState extends State<Avatar> with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))
    ..repeat(reverse: true);
  final _rng = Random();
  String? _eyes; // eyes_half | eyes_closed
  String? _mouth; // mouth_eh | mouth_ah | mouth_oh
  Timer? _blinkTimer, _mouthTimer;

  @override
  void initState() {
    super.initState();
    _scheduleBlink();
    widget.s.word.addListener(_onWord);
  }

  void _scheduleBlink() {
    _blinkTimer = Timer(Duration(milliseconds: 2500 + _rng.nextInt(3500)), () async {
      if (!mounted) return;
      for (final step in [('eyes_half', 60), ('eyes_closed', 90), ('eyes_half', 60), (null, 0)]) {
        setState(() => _eyes = step.$1);
        if (step.$2 > 0) await Future.delayed(Duration(milliseconds: step.$2));
        if (!mounted) return;
      }
      _scheduleBlink();
    });
  }

  void _onWord() {
    if (!mounted) return;
    setState(() => _mouth = const ['mouth_eh', 'mouth_ah', 'mouth_oh'][_rng.nextInt(3)]);
  }

  void _syncMouth() {
    final talking = widget.s.speaking;
    if (talking && _mouthTimer == null) {
      const shapes = ['mouth_eh', 'mouth_ah', 'mouth_oh', null, 'mouth_ah', 'mouth_eh', null];
      _mouthTimer = Timer.periodic(const Duration(milliseconds: 110), (_) {
        if (mounted) setState(() => _mouth = shapes[_rng.nextInt(shapes.length)]);
      });
    } else if (!talking && _mouthTimer != null) {
      _mouthTimer!.cancel();
      _mouthTimer = null;
      _mouth = null;
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    _blinkTimer?.cancel();
    _mouthTimer?.cancel();
    widget.s.word.removeListener(_onWord);
    super.dispose();
  }

  Widget _layer(String name, bool on) => AnimatedOpacity(
        opacity: on ? 1 : 0,
        duration: Duration(milliseconds: name == 'happy' ? 250 : 0),
        child: Image.asset('assets/yura/$name.webp', fit: BoxFit.contain, gaplessPlayback: true),
      );

  @override
  Widget build(BuildContext context) {
    _syncMouth();
    final s = widget.s;
    final side = min(widget.height, widget.width * 0.95);
    return Positioned(
      left: widget.width * widget.avatarX - side / 2,
      bottom: widget.lift,
      width: side,
      height: side,
      child: GestureDetector(
        onTap: s.talk,
        child: Stack(children: [
          // Aura in her colour, brighter while she talks.
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 600),
                margin: EdgeInsets.only(left: side * 0.12, right: side * 0.12, top: side * 0.1),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [s.glow.withValues(alpha: s.speaking || s.listening ? 0.45 : 0.28), Colors.transparent]),
                ),
              ),
            ),
          ),
          AnimatedBuilder(
            animation: _breath,
            builder: (_, child) => Transform.scale(
              scale: 1 + 0.01 * Curves.easeInOut.transform(_breath.value),
              alignment: Alignment.bottomCenter,
              child: child,
            ),
            child: Stack(fit: StackFit.expand, children: [
              Image.asset('assets/yura/base.webp', fit: BoxFit.contain, gaplessPlayback: true),
              _layer('eyes_half', _eyes == 'eyes_half'),
              _layer('eyes_closed', _eyes == 'eyes_closed'),
              _layer('mouth_eh', _mouth == 'mouth_eh'),
              _layer('mouth_ah', _mouth == 'mouth_ah'),
              _layer('mouth_oh', _mouth == 'mouth_oh'),
              _layer('happy', s.happy),
            ]),
          ),
        ]),
      ),
    );
  }
}

/* ---------------- Weather and season effects ---------------- */
class WeatherFx extends StatefulWidget {
  final String kind, season;
  final bool night, light;
  final ({double x, double y, double w, double h})? window;
  final Size size;
  const WeatherFx({super.key, required this.kind, required this.season, required this.night, required this.window, required this.light, required this.size});
  @override
  State<WeatherFx> createState() => _WeatherFxState();
}

class _P {
  String t;
  double x, y, v, s, p;
  Color c;
  _P(this.t, this.x, this.y, this.v, this.s, this.p, [this.c = Colors.white]);
}

class _WeatherFxState extends State<WeatherFx> with SingleTickerProviderStateMixin {
  late final AnimationController _tick = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  final _rng = Random();
  List<_P> _parts = [];
  late Rect _rect;
  Duration _last = Duration.zero;
  double _flash = 0;
  double _nextFlash = 5;

  double _r(double a, double b) => a + _rng.nextDouble() * (b - a);

  Rect _windowRect() {
    final W = widget.size.width, H = widget.size.height;
    final w = widget.window;
    if (w == null) return Offset.zero & widget.size;
    const iw = 1600.0, ih = 900.0;
    final sc = max(W / iw, H / ih);
    final dw = iw * sc, dh = ih * sc, ox = (W - dw) / 2, oy = (H - dh) / 2;
    return Rect.fromLTWH(ox + w.x * dw, oy + w.y * dh, w.w * dw, w.h * dh);
  }

  @override
  void initState() {
    super.initState();
    _rect = _windowRect();
    final area = _rect.width * _rect.height / 100000;
    final k = widget.light ? 0.45 : 1.0;
    int n(double x) => max(4, (x * area * k).round());
    final r = _rect;
    final list = <_P>[];
    if (widget.kind == 'rain' || widget.kind == 'storm') {
      final storm = widget.kind == 'storm';
      for (var i = 0; i < n(storm ? 90 : 60); i++) {
        list.add(_P('rain', _r(0, r.width), _r(0, r.height), _r(9, 14) * (storm ? 1.3 : 1), _r(10, 22), 0));
      }
      for (var i = 0; i < n(10); i++) {
        list.add(_P('drop', _r(0, r.width), _r(0, r.height), _r(0.1, 0.6), _r(1.2, 2.6), 0));
      }
    } else if (widget.kind == 'snow') {
      for (var i = 0; i < n(45); i++) {
        list.add(_P('snow', _r(0, r.width), _r(0, r.height), _r(0.5, 1.4), _r(1.8, 4), _r(0, 6)));
      }
    } else if (widget.kind == 'fog') {
      for (var i = 0; i < 5; i++) {
        list.add(_P('fog', _r(0, r.width), _r(r.height * 0.3, r.height), _r(0.1, 0.3), _r(0.4, 0.8) * r.width, 0));
      }
    }
    if (widget.kind == 'clear' || widget.kind == 'cloudy') {
      if (widget.season == 'spring') {
        for (var i = 0; i < n(9); i++) {
          list.add(_P('petal', _r(0, r.width), _r(0, r.height), _r(0.4, 0.9), _r(5, 8), _r(0, 6), _rng.nextBool() ? const Color(0xFFF6A9C4) : const Color(0xFFEE6F9A)));
        }
      }
      if (widget.season == 'autumn') {
        const leafs = [Color(0xFFE0902F), Color(0xFFC8562B), Color(0xFFE9B949)];
        for (var i = 0; i < n(8); i++) {
          list.add(_P('leaf', _r(0, r.width), _r(0, r.height), _r(0.5, 1.1), _r(7, 11), _r(0, 6), leafs[i % 3]));
        }
      }
      if (widget.season == 'summer' && widget.night) {
        for (var i = 0; i < n(10); i++) {
          list.add(_P('firefly', _r(0, r.width), _r(r.height * 0.4, r.height), 0, _r(2.2, 3.6), _r(0, 6)));
        }
      }
    }
    _parts = list;
    _tick.addListener(_step);
  }

  void _step() {
    final now = _tick.lastElapsedDuration ?? Duration.zero;
    var dt = (now - _last).inMicroseconds / 16667.0;
    _last = now;
    if (dt < 0 || dt > 3) dt = 1;
    final r = _rect;
    final t = DateTime.now().millisecondsSinceEpoch / 1000.0;
    for (final p in _parts) {
      switch (p.t) {
        case 'rain':
          p.y += p.v * dt;
          p.x -= p.v * 0.12 * dt;
          if (p.y > r.height) {
            p.y = -p.s;
            p.x = _r(0, r.width + 40);
          }
        case 'drop':
          p.y += p.v * dt;
          if (p.y > r.height) {
            p.y = -4;
            p.x = _r(0, r.width);
          }
        case 'snow':
          p.y += p.v * dt;
          p.x += sin(t + p.p) * 0.3 * dt;
          if (p.y > r.height) {
            p.y = -4;
            p.x = _r(0, r.width);
          }
        case 'fog':
          p.x += p.v * dt;
          if (p.x - p.s > r.width) p.x = -p.s;
        case 'petal' || 'leaf':
          p.y += p.v * dt;
          p.x += (sin(t * 0.8 + p.p) * 0.6 + (p.t == 'leaf' ? 0.25 : 0.4)) * dt;
          if (p.y > r.height + 10 || p.x > r.width + 10) {
            p.y = -10;
            p.x = _r(-20, r.width * 0.8);
          }
        case 'firefly':
          p.x += sin(t * 0.5 + p.p) * 0.25 * dt;
          p.y += cos(t * 0.4 + p.p) * 0.2 * dt;
      }
    }
    if (widget.kind == 'storm') {
      _nextFlash -= dt / 60;
      if (_nextFlash <= 0) {
        _flash = 1;
        _nextFlash = _r(6, 15);
      }
      _flash = max(0, _flash - 0.04 * dt);
    }
    setState(() {});
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(
          size: widget.size,
          painter: _FxPainter(_parts, _rect, widget.kind, widget.season, widget.window == null, _flash),
        ),
      );
}

class _FxPainter extends CustomPainter {
  final List<_P> parts;
  final Rect r;
  final String kind, season;
  final bool outdoor;
  final double flash;
  _FxPainter(this.parts, this.r, this.kind, this.season, this.outdoor, this.flash);

  @override
  void paint(Canvas canvas, Size size) {
    if (flash > 0) canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFDFE6FF).withValues(alpha: 0.45 * flash));
    canvas.save();
    canvas.clipRect(r);
    final wash = const {'rain': Color(0x47192340), 'storm': Color(0x610F162D), 'cloudy': Color(0x335A5F78), 'fog': Color(0x4DD7D7E4)}[kind];
    if (wash != null) {
      canvas.drawRect(r.deflate(6), Paint()
        ..color = wash
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    }
    if (season == 'winter' && !outdoor) {
      final rad = min(r.width, r.height) * 0.45;
      for (final c in [r.bottomLeft, r.bottomRight, r.topLeft, r.topRight]) {
        canvas.drawCircle(c, rad, Paint()
          ..shader = RadialGradient(colors: [const Color(0x6BEBF2FF), const Color(0x00EBF2FF)]).createShader(Rect.fromCircle(center: c, radius: rad)));
      }
    }
    canvas.translate(r.left, r.top);
    final rain = Paint()
      ..color = const Color(0x8CD2DEFF)
      ..strokeWidth = 1.5;
    for (final p in parts) {
      switch (p.t) {
        case 'rain':
          canvas.drawLine(Offset(p.x, p.y), Offset(p.x - p.s * 0.12, p.y + p.s), rain);
        case 'drop':
          canvas.drawOval(Rect.fromCenter(center: Offset(p.x, p.y), width: p.s * 1.6, height: p.s * 2), Paint()..color = const Color(0x8CE1EBFF));
        case 'snow':
          canvas.drawCircle(Offset(p.x, p.y), p.s, Paint()..color = const Color(0xD9FFFFFF));
        case 'fog':
          canvas.drawCircle(Offset(p.x, p.y), p.s, Paint()
            ..shader = RadialGradient(colors: [const Color(0x47E1E1EB), const Color(0x00E1E1EB)])
                .createShader(Rect.fromCircle(center: Offset(p.x, p.y), radius: p.s)));
        case 'petal' || 'leaf':
          canvas.save();
          canvas.translate(p.x, p.y);
          canvas.rotate(DateTime.now().millisecondsSinceEpoch / 1000 * 1.2 + p.p);
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: p.s * 2, height: p.s * (p.t == 'leaf' ? 1.1 : 0.9)), Paint()..color = p.c.withValues(alpha: 0.85));
          canvas.restore();
        case 'firefly':
          final a = 0.35 + 0.35 * sin(DateTime.now().millisecondsSinceEpoch / 500 + p.p);
          canvas.drawCircle(Offset(p.x, p.y), p.s * 2.5, Paint()
            ..color = const Color(0xFFFFE27A).withValues(alpha: a * 0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
          canvas.drawCircle(Offset(p.x, p.y), p.s, Paint()..color = const Color(0xFFFFE67A).withValues(alpha: a));
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
