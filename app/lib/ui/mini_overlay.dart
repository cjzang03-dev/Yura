// Tiny Yura: a little chibi Yura that floats over other apps, so Hiro can see
// she's awake. She bobs, waves hello, sits when it's quiet, listens, thinks,
// and sleeps at night. Tap her to talk; drag her anywhere; long-press to hide.
// This runs in its own small Flutter engine inside the overlay window.
import 'dart:async';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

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
  String _pose = 'wave'; // stand, wave, sit, listen, think, sleep
  String _told = 'idle'; // what the main app says she's doing
  DateTime _since = DateTime.now();
  StreamSubscription? _sub;
  Timer? _tick;
  late final AnimationController _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void initState() {
    super.initState();
    _sub = FlutterOverlayWindow.overlayListener.listen((e) {
      if (e is Map && e['pose'] is String) {
        _told = e['pose'] as String;
        _since = DateTime.now();
        _update();
      }
    });
    _tick = Timer.periodic(const Duration(seconds: 3), (_) => _update());
    Future.delayed(const Duration(milliseconds: 2600), _update); // wave hello, then settle
  }

  void _update() {
    if (!mounted) return;
    final quiet = DateTime.now().difference(_since).inSeconds;
    final p = switch (_told) {
      'listen' => 'listen',
      'think' => 'think',
      'talk' => 'wave',
      'sleep' => 'sleep',
      _ => quiet > 25 ? 'sit' : 'stand',
    };
    if (p != _pose && !(_pose == 'wave' && DateTime.now().difference(_since).inMilliseconds < 2500 && _told == 'idle')) {
      setState(() => _pose = p);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tick?.cancel();
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final busy = _pose == 'listen' || _pose == 'think' || _pose == 'wave';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FlutterOverlayWindow.shareData({'tap': true}),
      onLongPress: () async {
        await FlutterOverlayWindow.shareData({'hidden': true});
        await FlutterOverlayWindow.closeOverlay();
      },
      child: AnimatedBuilder(
        animation: _bob,
        builder: (_, child) {
          final t = _bob.value * 2 * pi;
          // Sleeping: slow breathing. Otherwise: a cheerful little bob.
          final dy = _pose == 'sleep' ? 0.0 : -(sin(t).abs()) * (busy ? 5 : 2.5);
          final sc = _pose == 'sleep' ? 1 + 0.02 * sin(t / 2) : 1.0;
          return Transform.translate(offset: Offset(0, dy), child: Transform.scale(scale: sc, alignment: Alignment.bottomCenter, child: child));
        },
        child: Stack(alignment: Alignment.bottomCenter, children: [
          // a soft shadow under her feet, so she looks like she's standing on the app
          Positioned(
            bottom: 0,
            child: Container(
              width: 46,
              height: 9,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const RadialGradient(colors: [Color(0x66000000), Colors.transparent])),
            ),
          ),
          // soft glow behind her while she listens
          if (_pose == 'listen')
            Container(
              width: 70,
              height: 70,
              margin: const EdgeInsets.only(bottom: 40),
              decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x99A66BFF), blurRadius: 30, spreadRadius: 6)]),
            ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: Image.asset('assets/mini/$_pose.webp', key: ValueKey(_pose), height: 128, fit: BoxFit.contain, gaplessPlayback: true),
          ),
          if (_pose == 'sleep')
            const Positioned(top: 4, right: 10, child: Text('z z', style: TextStyle(color: Color(0xFFD9C8FF), fontWeight: FontWeight.w700, fontSize: 14))),
        ]),
      ),
    );
  }
}
