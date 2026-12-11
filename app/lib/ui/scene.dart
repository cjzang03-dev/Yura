// Weather and season effects that fall behind Yura: rain, storm, snow, fog,
// spring petals, autumn leaves, summer fireflies.
import 'dart:math';
import 'package:material_ui/material_ui.dart';

/* ---------------- Weather and season effects ---------------- */
class WeatherFx extends StatefulWidget {
  final String kind, season;
  final bool night, light;
  /// The windows on the screen. Rain, snow, petals and leaves fall only there
  /// (outside); none means the whole screen (outdoors).
  final List<Rect>? windows;
  final Size size;
  const WeatherFx({super.key, required this.kind, required this.season, required this.night, required this.windows, required this.light, required this.size});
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
    final w = widget.windows;
    if (w == null || w.isEmpty) return Offset.zero & widget.size;
    return w.reduce((a, b) => a.expandToInclude(b));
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
          painter: _FxPainter(_parts, _rect, widget.windows, widget.kind, widget.season, widget.windows == null, _flash),
        ),
      );
}

class _FxPainter extends CustomPainter {
  final List<_P> parts;
  final Rect r;
  final List<Rect>? windows;
  final String kind, season;
  final bool outdoor;
  final double flash;
  _FxPainter(this.parts, this.r, this.windows, this.kind, this.season, this.outdoor, this.flash);

  @override
  void paint(Canvas canvas, Size size) {
    if (flash > 0) canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFDFE6FF).withValues(alpha: 0.45 * flash));
    canvas.save();
    final w = windows;
    if (w == null || w.isEmpty) {
      canvas.clipRect(r);
    } else {
      final path = Path();
      for (final x in w) {
        path.addRect(x);
      }
      canvas.clipPath(path);
    }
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
