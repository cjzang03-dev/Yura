// Decorations on special days, drawn over her room (no extra pictures needed).
//   christmas → fairy lights across the top, snow outside her window
//   newyear   → golden lights, confetti, fireworks in the window around midnight
//   bhutan    → little Bhutan flags (National Day, King's birthday…)
//   losar / tshechu → prayer flags and a warm golden glow
//   dashain   → marigold garland, kites outside her window
//   birthday  → balloons and confetti
// Two layers: [outside] is behind Yura, in her windows only; the front layer
// hangs across the top of the screen and floats in front.

import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

class FestiveFx extends StatefulWidget {
  final String kind;
  final bool outside, night, light, fireworks;
  final List<Rect> windows;
  final Size size;
  const FestiveFx({
    super.key,
    required this.kind,
    required this.outside,
    required this.size,
    this.windows = const [],
    this.night = false,
    this.light = false,
    this.fireworks = false,
  });

  @override
  State<FestiveFx> createState() => _FestiveFxState();
}

class _Bit {
  double x, y, v, s, a, spin;
  Color c;
  _Bit(this.x, this.y, this.v, this.s, this.a, this.spin, this.c);
}

class _Burst {
  final Offset at;
  final Color c;
  double age = 0;
  _Burst(this.at, this.c);
}

class _FestiveFxState extends State<FestiveFx> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _rng = Random();
  double _t = 0;
  Duration _last = Duration.zero;
  final List<_Bit> _bits = [];
  final List<_Burst> _bursts = [];
  double _nextBurst = 0.5;

  double _r(double a, double b) => a + _rng.nextDouble() * (b - a);
  // Balloons float at the sides, never over her face.
  double _side() => _rng.nextBool() ? _r(0.05, 0.2) : _r(0.8, 0.95);
  Rect get _win => widget.windows.isEmpty ? Rect.zero : widget.windows.reduce((a, b) => a.expandToInclude(b));

  static const _confetti = [Color(0xFFFFD45A), Color(0xFFFF6B8B), Color(0xFF6BD4FF), Color(0xFF9BFF8A), Color(0xFFC59BFF), Color(0xFFFFFFFF)];
  static const _balloons = [Color(0xFFFF5D7A), Color(0xFF5DB6FF), Color(0xFFFFC94D), Color(0xFF8E7DFF), Color(0xFF6EE0A6)];

  @override
  void initState() {
    super.initState();
    final w = widget.size.width, h = widget.size.height;
    final few = widget.light ? 0.5 : 1.0;
    if (widget.outside) {
      final win = _win;
      if (!win.isEmpty) {
        if (widget.kind == 'christmas') {
          for (var i = 0; i < (40 * few).round(); i++) {
            _bits.add(_Bit(_r(win.left, win.right), _r(win.top, win.bottom), _r(18, 40), _r(1.2, 2.6), _r(0.5, 0.95), _r(0, 6.28), Colors.white));
          }
        } else if (widget.kind == 'dashain') {
          for (var i = 0; i < 2; i++) {
            _bits.add(_Bit(_r(win.left + 20, win.right - 20), _r(win.top + 10, win.top + win.height * 0.45), _r(4, 9), _r(14, 20), 1, _r(0, 6.28),
                const [Color(0xFFFF5A36), Color(0xFF3E7BFF), Color(0xFFFFC300)][i % 3]));
          }
        }
      }
    } else {
      if (const ['newyear', 'birthday'].contains(widget.kind)) {
        for (var i = 0; i < (45 * few).round(); i++) {
          _bits.add(_Bit(_r(0, w), _r(-h * 0.3, h), _r(26, 55), _r(6, 10), _r(0.75, 1), _r(0, 6.28), _confetti[i % _confetti.length]));
        }
      }
      if (widget.kind == 'birthday') {
        for (var i = 0; i < 5; i++) {
          _bits.add(_Bit(_side() * w, _r(0.35, 1.3) * h, -_r(14, 26), _r(20, 28), 1, -1, _balloons[i]));
        }
      }
    }
    _ticker = createTicker(_step)..start();
  }

  void _step(Duration now) {
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = now;
    _t += dt;
    final w = widget.size.width, h = widget.size.height;
    final win = _win;
    for (final b in _bits) {
      if (widget.outside && widget.kind == 'christmas') {
        b.y += b.v * dt;
        b.x += sin(_t + b.spin) * 6 * dt;
        if (b.y > win.bottom) {
          b.y = win.top;
          b.x = _r(win.left, win.right);
        }
      } else if (widget.outside && widget.kind == 'dashain') {
        b.x += sin(_t * 0.4 + b.spin) * b.v * dt;
        b.y += cos(_t * 0.5 + b.spin) * b.v * 0.6 * dt;
        b.x = b.x.clamp(win.left + 10, win.right - 10);
        b.y = b.y.clamp(win.top + 8, win.top + win.height * 0.6);
      } else if (b.spin == -1) {
        // balloon: rises and sways
        b.y += b.v * dt;
        b.x += sin(_t * 0.8 + b.s) * 8 * dt;
        if (b.y < -80) {
          b.y = h + _r(40, 200);
          b.x = _side() * w;
        }
      } else {
        // confetti
        b.y += b.v * dt;
        b.x += sin(_t * 1.3 + b.spin) * 14 * dt;
        b.spin += dt * 3;
        if (b.y > h + 10) {
          b.y = -10;
          b.x = _r(0, w);
        }
      }
    }
    if (widget.outside && widget.fireworks && !win.isEmpty) {
      _nextBurst -= dt;
      if (_nextBurst <= 0) {
        _nextBurst = _r(0.7, 1.8);
        _bursts.add(_Burst(Offset(_r(win.left + 15, win.right - 15), _r(win.top + 10, win.top + win.height * 0.55)), _confetti[_rng.nextInt(5)]));
      }
      for (final b in _bursts) {
        b.age += dt;
      }
      _bursts.removeWhere((b) => b.age > 1.6);
    }
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            size: widget.size,
            painter: _FestivePainter(this),
          ),
        ),
      );
}

class _FestivePainter extends CustomPainter {
  final _FestiveFxState st;
  _FestivePainter(this.st);

  FestiveFx get w => st.widget;

  @override
  void paint(Canvas canvas, Size size) {
    if (w.outside) {
      _outside(canvas);
      return;
    }
    switch (w.kind) {
      case 'christmas':
        _lights(canvas, size, const [Color(0xFFFF4D4D), Color(0xFF4DFF88), Color(0xFFFFD45A), Color(0xFF5DA8FF)]);
        _glow(canvas, size, const Color(0xFFFF9A5A), 0.10);
      case 'newyear':
        _lights(canvas, size, const [Color(0xFFFFD45A), Color(0xFFFFF1C0)]);
        _confetti(canvas);
      case 'bhutan':
        _bunting(canvas, size, flags: 'bhutan');
      case 'losar' || 'tshechu':
        _bunting(canvas, size, flags: 'prayer');
        _glow(canvas, size, const Color(0xFFFFC25A), 0.12);
      case 'dashain':
        _marigolds(canvas, size);
      case 'birthday':
        _confetti(canvas);
        _balloons(canvas);
    }
  }

  void _outside(Canvas canvas) {
    if (w.windows.isEmpty) return;
    final clip = Path();
    for (final r in w.windows) {
      clip.addRect(r);
    }
    canvas.save();
    canvas.clipPath(clip);
    final p = Paint();
    if (w.kind == 'christmas') {
      for (final b in st._bits) {
        p.color = Colors.white.withValues(alpha: b.a);
        canvas.drawCircle(Offset(b.x, b.y), b.s, p);
      }
    }
    if (w.kind == 'dashain') {
      for (final b in st._bits) {
        _kite(canvas, Offset(b.x, b.y), b.s, b.c, sin(st._t + b.spin) * 0.15);
      }
    }
    for (final b in st._bursts) {
      final k = (b.age / 1.6).clamp(0.0, 1.0);
      final radius = 6 + 46 * Curves.easeOut.transform(k);
      final fade = 1 - k;
      p
        ..color = b.c.withValues(alpha: fade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
      for (var i = 0; i < 14; i++) {
        final a = i / 14 * 2 * pi;
        canvas.drawCircle(b.at + Offset(cos(a), sin(a) + 0.25 * k) * radius, 2.2 * fade + 0.6, p);
      }
      p.maskFilter = null;
      if (k < 0.15) {
        p.color = Colors.white.withValues(alpha: 0.6 * (1 - k / 0.15));
        canvas.drawCircle(b.at, 10, p);
      }
    }
    canvas.restore();
  }

  /// Two swags of fairy lights across the top, twinkling.
  void _lights(Canvas canvas, Size size, List<Color> colors) {
    final wire = Paint()
      ..color = const Color(0xFF2B3A2B).withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    final glow = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    final bulb = Paint();
    var i = 0;
    for (final (x0, x1, y0, sag) in [(-10.0, size.width * 0.52, size.height * 0.035, size.height * 0.05), (size.width * 0.48, size.width + 10, size.height * 0.03, size.height * 0.055)]) {
      Offset at(double t) => Offset(x0 + (x1 - x0) * t, y0 + sag * 4 * t * (1 - t));
      final path = Path()..moveTo(at(0).dx, at(0).dy);
      for (var k = 1; k <= 30; k++) {
        final o = at(k / 30);
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(path, wire);
      final n = max(6, ((x1 - x0) / 26).round());
      for (var k = 1; k < n; k++) {
        final o = at(k / n) + const Offset(0, 4);
        final c = colors[i % colors.length];
        final tw = 0.55 + 0.45 * sin(st._t * 2.2 + i * 1.7);
        glow.color = c.withValues(alpha: 0.75 * tw);
        canvas.drawCircle(o + const Offset(0, 2), 11, glow);
        bulb.color = Color.lerp(c, Colors.white, 0.3 * tw)!;
        canvas.drawOval(Rect.fromCenter(center: o + const Offset(0, 2), width: 8, height: 11), bulb);
        bulb.color = const Color(0xFF3A4A3A);
        canvas.drawRect(Rect.fromCenter(center: o - const Offset(0, 4), width: 4, height: 3), bulb);
        i++;
      }
    }
  }

  /// A string of little flags across the top, swaying.
  void _bunting(Canvas canvas, Size size, {required String flags}) {
    final y0 = size.height * 0.03, sag = size.height * 0.045;
    final cord = Paint()
      ..color = const Color(0xFF6B5B4B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    Offset at(double t) => Offset(-6 + (size.width + 12) * t, y0 + sag * 4 * t * (1 - t));
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var k = 1; k <= 30; k++) {
      final o = at(k / 30);
      path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path, cord);
    const prayer = [Color(0xFF2F6BFF), Color(0xFFF7F7F2), Color(0xFFE53935), Color(0xFF2EAD5B), Color(0xFFFFC928)];
    final n = (size.width / 30).round();
    final p = Paint();
    for (var k = 0; k < n; k++) {
      final o = at((k + 0.5) / n);
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.scale(1.25);
      canvas.translate(-o.dx, -o.dy);
      final sway = sin(st._t * 1.6 + k * 0.7) * 0.08;
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(sway);
      if (flags == 'prayer') {
        p.color = prayer[k % 5].withValues(alpha: 0.92);
        canvas.drawRect(const Rect.fromLTWH(-10, 0, 20, 24), p);
        p.color = Colors.black.withValues(alpha: 0.12);
        for (var l = 0; l < 4; l++) {
          canvas.drawRect(Rect.fromLTWH(-7, 5.0 + l * 4.5, 14, 1.2), p);
        }
      } else {
        // Bhutan flag: yellow over orange, split corner to corner, a white dragon line.
        final tri = Path()
          ..moveTo(-11, 0)
          ..lineTo(11, 0)
          ..lineTo(0, 26)
          ..close();
        canvas.save();
        canvas.clipPath(tri);
        p.color = const Color(0xFFFFD520);
        canvas.drawRect(const Rect.fromLTWH(-11, 0, 22, 26), p);
        p.color = const Color(0xFFFF4E12);
        canvas.drawPath(Path()
          ..moveTo(11, 0)
          ..lineTo(11, 26)
          ..lineTo(-11, 26)
          ..close(), p);
        p
          ..color = Colors.white.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6;
        canvas.drawLine(const Offset(-6, 5), const Offset(6, 15), p);
        p.style = PaintingStyle.fill;
        canvas.restore();
      }
      canvas.restore();
      canvas.restore();
    }
  }

  void _marigolds(Canvas canvas, Size size) {
    final y0 = size.height * 0.03, sag = size.height * 0.05;
    Offset at(double t) => Offset(-6 + (size.width + 12) * t, y0 + sag * 4 * t * (1 - t));
    final p = Paint();
    final n = (size.width / 9).round();
    for (var k = 0; k <= n; k++) {
      final o = at(k / n);
      p.color = k % 7 == 3 ? const Color(0xFF3E9B4F) : Color.lerp(const Color(0xFFFF8C00), const Color(0xFFFFC300), (k % 3) / 2)!;
      canvas.drawCircle(o, k % 7 == 3 ? 3.5 : 5.5, p);
    }
    // hanging strands
    for (var j = 1; j < 6; j++) {
      final top = at(j / 6);
      for (var k = 1; k < 5; k++) {
        p.color = Color.lerp(const Color(0xFFFF8C00), const Color(0xFFFFC300), (k % 2).toDouble())!;
        canvas.drawCircle(top + Offset(sin(st._t + j) * k * 0.6, k * 9.0), 4.5, p);
      }
    }
  }

  void _kite(Canvas canvas, Offset o, double s, Color c, double tilt) {
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.rotate(tilt);
    final p = Paint()..color = c;
    canvas.drawPath(Path()
      ..moveTo(0, -s)
      ..lineTo(s * 0.7, 0)
      ..lineTo(0, s)
      ..lineTo(-s * 0.7, 0)
      ..close(), p);
    p
      ..color = Colors.white.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    canvas.drawLine(Offset(0, s), Offset(-s * 0.4, s * 3), p);
    canvas.restore();
  }

  void _confetti(Canvas canvas) {
    final p = Paint();
    for (final b in st._bits) {
      if (b.spin == -1) continue;
      p.color = b.c.withValues(alpha: b.a);
      canvas.save();
      canvas.translate(b.x, b.y);
      canvas.rotate(b.spin);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: b.s, height: b.s * 0.5 * (0.4 + 0.6 * cos(b.spin * 2).abs())), p);
      canvas.restore();
    }
  }

  void _balloons(Canvas canvas) {
    final p = Paint();
    final str = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final b in st._bits) {
      if (b.spin != -1) continue;
      final o = Offset(b.x, b.y);
      canvas.drawLine(o + Offset(0, b.s * 1.2), o + Offset(sin(st._t + b.s) * 6, b.s * 3.2), str);
      p.color = b.c.withValues(alpha: 0.9);
      canvas.drawOval(Rect.fromCenter(center: o, width: b.s * 1.7, height: b.s * 2.2), p);
      p.color = Colors.white.withValues(alpha: 0.35);
      canvas.drawOval(Rect.fromCenter(center: o + Offset(-b.s * 0.35, -b.s * 0.45), width: b.s * 0.4, height: b.s * 0.6), p);
    }
  }

  void _glow(Canvas canvas, Size size, Color c, double a) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(center: const Alignment(0, 1.1), radius: 1.1, colors: [c.withValues(alpha: a), c.withValues(alpha: 0)])
            .createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_FestivePainter old) => true;
}
