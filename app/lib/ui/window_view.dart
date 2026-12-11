// The view outside her windows, drawn by the app, so every picture shows the
// same sky: time of day (dawn, day, golden evening, night with stars and moon),
// weather (clear, cloudy, fog, rain, storm, snow) and season (green summer,
// golden autumn, pink spring blossoms, snowy winter mountains).
// It is painted into the window shapes of the picture (assets/yura/win_<id>.png),
// replacing whatever view the picture came with.

import 'dart:math';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import '../core/room_light.dart';
import '../core/scenes.dart';

class WindowView extends StatefulWidget {
  final String id, weather, season;
  final RoomLight light;
  const WindowView({super.key, required this.id, required this.light, required this.weather, required this.season});

  @override
  State<WindowView> createState() => _WindowViewState();
}

class _WindowViewState extends State<WindowView> {
  ui.Image? _mask;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener((info, _) {
    if (mounted) setState(() => _mask = info.image);
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(WindowView old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) _resolve();
  }

  void _resolve() {
    _stream?.removeListener(_listener);
    _stream = AssetImage('assets/yura/win_${widget.id}.png').resolve(createLocalImageConfiguration(context));
    _stream!.addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _mask;
    final rects = yuraWindows[widget.id];
    if (m == null || rects == null || rects.isEmpty) return const SizedBox();
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: OutsidePainter(mask: m, rects: rects, light: widget.light, weather: widget.weather, season: widget.season),
      ),
    );
  }
}

class OutsidePainter extends CustomPainter {
  final ui.Image mask;
  final List<List<double>> rects;
  final RoomLight light;
  final String weather, season;
  OutsidePainter({required this.mask, required this.rects, required this.light, required this.weather, required this.season});

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t.clamp(0.0, 1.0))!;

  /// Sky colours (top, bottom) for this light and weather.
  (Color, Color) sky() {
    var top = const Color(0xFF6FA8E6), bottom = const Color(0xFFCFE6FA);
    // dawn / sunset
    top = _mix(top, const Color(0xFF7A78B8), light.golden * 0.6);
    bottom = _mix(bottom, const Color(0xFFFFB27A), light.golden);
    // clouds, rain, fog
    final grey = max(light.grey, weather == 'fog' ? 0.8 : 0.0);
    top = _mix(top, const Color(0xFF8D97A6), grey);
    bottom = _mix(bottom, const Color(0xFFC3CAD3), grey);
    // night
    top = _mix(top, const Color(0xFF050A1E), light.night);
    bottom = _mix(bottom, const Color(0xFF17244A), light.night);
    return (top, bottom);
  }

  /// Mountain and ground colours for the season (far ridge, near ridge, ground).
  (Color, Color, Color) land() {
    final snowy = season == 'winter' || weather == 'snow';
    var far = const Color(0xFF7D93B5), near = const Color(0xFF3F6B4F), ground = const Color(0xFF6E9B54);
    if (snowy) {
      far = const Color(0xFFE6ECF5);
      near = const Color(0xFF6F8796);
      ground = const Color(0xFFF2F5FA);
    } else if (season == 'autumn') {
      near = const Color(0xFF8A6A35);
      ground = const Color(0xFFB98B3E);
    } else if (season == 'spring') {
      near = const Color(0xFF4F8A55);
      ground = const Color(0xFF86B860);
    }
    final grey = max(light.grey, weather == 'fog' ? 0.8 : 0.0);
    far = _mix(far, const Color(0xFFB8C0CB), grey * 0.6);
    near = _mix(near, const Color(0xFF7D8794), grey * 0.4);
    far = _mix(far, const Color(0xFFFFB98A), light.golden * 0.35);
    // Night: dark, a little blue (snow still glows faintly).
    far = _mix(far, snowy ? const Color(0xFF3A4766) : const Color(0xFF0E1630), light.night * 0.92);
    near = _mix(near, const Color(0xFF070C1C), light.night * 0.95);
    ground = _mix(ground, snowy ? const Color(0xFF2C3654) : const Color(0xFF080E1E), light.night * 0.92);
    return (far, near, ground);
  }

  @override
  void paint(Canvas canvas, Size size) {
    Rect r(List<double> f) => Rect.fromLTRB(f[0] * size.width, f[1] * size.height, f[2] * size.width, f[3] * size.height);
    final u = rects.map(r).reduce((a, b) => a.expandToInclude(b));
    if (u.isEmpty) return;
    final all = Offset.zero & size;
    canvas.saveLayer(all, Paint());
    final (top, bottom) = sky();
    canvas.drawRect(
      all,
      Paint()..shader = ui.Gradient.linear(Offset(0, u.top), Offset(0, u.bottom), [top, bottom]),
    );
    final h = u.height, unit = max(u.width, h);
    final rnd = Random(7);
    // Stars and the moon on clear nights.
    final clear = cloudOf(weather) < 0.3; // no stars, moon or low sun behind clouds, rain or snow
    if (light.night > 0.4 && clear) {
      final star = Paint()..color = Colors.white.withValues(alpha: 0.85 * light.night);
      for (var i = 0; i < 40; i++) {
        canvas.drawCircle(Offset(u.left + rnd.nextDouble() * u.width, u.top + rnd.nextDouble() * h * 0.55), 0.6 + rnd.nextDouble() * 1.1, star);
      }
      final moon = Offset(u.left + u.width * 0.68, u.top + h * 0.16);
      canvas.drawCircle(moon, unit * 0.07, Paint()
        ..color = const Color(0xFFFFF6D8).withValues(alpha: 0.35 * light.night)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
      canvas.drawCircle(moon, unit * 0.035, Paint()..color = const Color(0xFFFFF6D8).withValues(alpha: light.night));
    }
    // The sun low in the sky at dawn and sunset.
    if (light.golden > 0.2 && clear) {
      canvas.drawCircle(Offset(u.left + u.width * 0.3, u.top + h * 0.55), unit * 0.09, Paint()
        ..color = const Color(0xFFFFD49A).withValues(alpha: 0.7 * light.golden)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    }
    // Clouds.
    final cloudy = cloudOf(weather) >= 0.3;
    final cloudCol = _mix(_mix(Colors.white, const Color(0xFF9AA3AF), light.grey), const Color(0xFF1A2440), light.night * 0.9);
    final cloud = Paint()
      ..color = cloudCol.withValues(alpha: cloudy ? 0.85 : 0.5)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, unit * 0.03);
    for (var i = 0; i < (cloudy ? 7 : 3); i++) {
      final c = Offset(u.left + rnd.nextDouble() * u.width, u.top + h * (0.1 + rnd.nextDouble() * 0.3));
      canvas.drawOval(Rect.fromCenter(center: c, width: unit * (0.25 + rnd.nextDouble() * 0.3), height: unit * (0.07 + rnd.nextDouble() * 0.06)), cloud);
    }
    // Mountains (far, with snow on top in winter) and the near hills.
    final (far, near, ground) = land();
    Path ridge(double base, double amp, double f1, double f2, double phase) {
      final p = Path()..moveTo(u.left - 2, u.bottom + 2);
      for (var x = u.left - 2; x <= u.right + 2; x += 3) {
        final k = (x - u.left) / unit;
        p.lineTo(x, u.top + h * base - h * amp * (0.55 * sin(k * f1 + phase) + 0.45 * sin(k * f2 + phase * 2.3)).abs());
      }
      p
        ..lineTo(u.right + 2, u.bottom + 2)
        ..close();
      return p;
    }

    canvas.drawPath(ridge(0.7, 0.32, 6.0, 13.0, 0.4), Paint()..color = far);
    canvas.drawPath(ridge(0.84, 0.14, 9.0, 21.0, 1.7), Paint()..color = near);
    if (season == 'spring' && light.night < 0.6) {
      final bloom = Paint()..color = const Color(0xFFFFB7D0).withValues(alpha: 0.8 * (1 - light.night));
      for (var i = 0; i < 18; i++) {
        canvas.drawCircle(Offset(u.left + rnd.nextDouble() * u.width, u.top + h * (0.8 + rnd.nextDouble() * 0.1)), unit * 0.012, bloom);
      }
    }
    canvas.drawRect(Rect.fromLTRB(u.left - 2, u.top + h * 0.92, u.right + 2, u.bottom + 2), Paint()..color = ground);
    // Fog: a soft white veil.
    if (weather == 'fog') {
      canvas.drawRect(all, Paint()..color = _mix(const Color(0xFFDDE2E8), const Color(0xFF243052), light.night).withValues(alpha: 0.45));
    }
    // Only inside the window shapes; a faint glass sheen.
    canvas.drawImageRect(mask, Rect.fromLTWH(0, 0, mask.width.toDouble(), mask.height.toDouble()), all, Paint()..blendMode = BlendMode.dstIn);
    canvas.restore();
  }

  @override
  bool shouldRepaint(OutsidePainter old) =>
      old.mask != mask || old.light != light || old.weather != weather || old.season != season || old.rects != rects;
}
