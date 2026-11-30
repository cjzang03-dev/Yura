// Full-body Yura. In her room she walks in, stands when you talk and sits
// when it's quiet (now and then she takes a little walk). In the park she
// strolls while the path moves past her; in the café she stands by the window.
// On special days she wears her kira.
import 'dart:async';
import 'dart:math';
import 'dart:ui' show ImageFilter;
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/occasions.dart';
import '../core/world.dart';
import 'sway_image.dart';

class _Pose {
  final String asset;
  final double w, h, focus; // picture size, and where her body is (0..1 across)
  final double fill; // share of the screen height the picture uses
  const _Pose(this.asset, this.w, this.h, this.focus, this.fill);
}

// Whole pictures (Yura and her room together).
const _poses = {
  'stand': _Pose('assets/poses/stand.webp', 941, 1672, 0.5, 1),
  'sit': _Pose('assets/poses/sit.webp', 1672, 941, 0.53, 0.66),
  'kira': _Pose('assets/poses/kira.webp', 1190, 1322, 0.5, 1),
  'sleep': _Pose('assets/poses/sleep_loop.webp', 480, 864, 0.5, 1), // asleep, breathing (animated)
  'toBed': _Pose('assets/poses/to_bed.webp', 480, 864, 0.5, 1), // yawns, walks to bed, lies down (plays once)
  'wake': _Pose('assets/poses/wake.webp', 480, 864, 0.5, 1), // opens her eyes, yawns, sits up (plays once)
  'pajamas': _Pose('assets/poses/pajamas.webp', 941, 1672, 0.5, 1), // just woken up, sleepy
  'talk': _Pose('assets/poses/talk_loop.webp', 480, 864, 0.5, 1), // animated: talking with her hands
};

// Yura cut out, to put in front of any place: picture size and her outline.
const _standCut = (asset: 'assets/poses/stand_cut.webp', w: 941.0, h: 1672.0, top: 15.0, bottom: 1672.0, cx: 480.0);
// Her walking animation (cut out of a video, one smooth loop).
const _walkLoop = (asset: 'assets/poses/walk_loop.webp', w: 480.0, h: 864.0, top: 6.0, bottom: 820.0, cx: 215.0);
const _roomPath = (asset: 'assets/poses/walk_room.webp', w: 1152.0, h: 941.0);

/// Alignment that puts `focus` (0..1 across the picture) in the middle of the box.
double alignFor(double focus, double imgW, double imgH, double boxW, double boxH) {
  final scale = max(boxW / imgW, boxH / imgH);
  final shownW = boxW / scale;
  if (imgW - shownW < 1) return 0;
  final left = (focus * imgW - shownW / 2).clamp(0.0, imgW - shownW);
  return left / (imgW - shownW) * 2 - 1;
}

/// Which way Yura is shown: whole picture, or cut out in front of a place.
String choosePose({required String place, required bool kira, required bool talking, required bool walking, required int quietSeconds, bool speaking = false, bool sleeping = false, bool pajamas = false, String? oneShot}) {
  if (oneShot != null) return oneShot; // going to bed / waking up
  if (sleeping) return 'sleep';
  if (pajamas) return 'pajamas'; // woken at night: sleepy, in pajamas, in her bedroom
  if (kira) return 'kira';
  if (walking) return 'walk';
  if (place == 'garden') return talking ? 'standOut' : 'walk'; // a stroll in the park
  if (place == 'cafe') return 'standOut';
  if (speaking) return 'talk'; // her real talking animation, with gestures
  return talking ? 'stand' : (quietSeconds > 40 ? 'sit' : 'stand');
}

class PoseScene extends StatefulWidget {
  final YuraState s;
  const PoseScene({super.key, required this.s});
  @override
  State<PoseScene> createState() => _PoseSceneState();
}

class _PoseSceneState extends State<PoseScene> with TickerProviderStateMixin {
  DateTime _active = DateTime.now();
  DateTime _walkUntil = DateTime.now().add(const Duration(seconds: 6)); // she walks in when the app opens
  DateTime _lastStroll = DateTime.now();
  String _place = '';
  // Short scenes that play once: going to bed, waking up.
  String? _oneShot;
  DateTime _oneShotUntil = DateTime(2000);
  bool _wasSleeping = false;

  void _play(String pose, Duration length) {
    // Start the animation from its first frame.
    PaintingBinding.instance.imageCache.evict(AssetImage(_poses[pose]!.asset));
    _oneShot = pose;
    _oneShotUntil = DateTime.now().add(length);
    Future.delayed(length + const Duration(milliseconds: 50), () {
      if (mounted) setState(() => _oneShot = null);
    });
  }
  Timer? _tick;
  late final AnimationController _scroll = AnimationController(vsync: this, duration: const Duration(seconds: 30))..repeat();
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))..repeat(reverse: true);

  YuraState get s => widget.s;

  @override
  void initState() {
    super.initState();
    _place = s.place;
    _wasSleeping = s.sleeping;
    s.addListener(_onState);
    _tick = Timer.periodic(const Duration(seconds: 2), (_) => _update());
  }

  void _onState() {
    if (s.sleeping != _wasSleeping) {
      _wasSleeping = s.sleeping;
      if (s.settings.look == 'full') {
        s.sleeping ? _play('toBed', const Duration(milliseconds: 3700)) : _play('wake', const Duration(milliseconds: 1950));
      }
    }
    if (s.listening || s.speaking || s.busy) _active = DateTime.now();
    if (s.place != _place) {
      _place = s.place;
      _walkUntil = DateTime.now().add(const Duration(seconds: 6)); // she walks to the new place
    }
    _update();
  }

  void _update() {
    if (!mounted) return;
    final now = DateTime.now();
    // Now and then, when it's quiet in her room, she takes a little walk.
    if (s.place == 'room' && now.difference(_active).inMinutes >= 3 && now.difference(_lastStroll).inMinutes >= 4) {
      _lastStroll = now;
      _walkUntil = now.add(const Duration(seconds: 10));
    }
    setState(() {});
  }

  @override
  void dispose() {
    s.removeListener(_onState);
    _tick?.cancel();
    _scroll.dispose();
    _breath.dispose();
    super.dispose();
  }

  String get _pose {
    final talking = s.listening || s.speaking || s.busy;
    return choosePose(
      place: s.place,
      kira: wearsKira(s.settings.outfit, DateTime.now()),
      talking: talking,
      speaking: s.speaking,
      sleeping: s.sleeping,
      pajamas: s.pajamas,
      oneShot: _oneShot != null && DateTime.now().isBefore(_oneShotUntil) ? _oneShot : null,
      walking: !talking && DateTime.now().isBefore(_walkUntil),
      quietSeconds: DateTime.now().difference(_active).inSeconds,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pose = _pose;
    final night = s.time == 'night';
    return GestureDetector(
      onTap: s.listening || s.speaking ? s.stopAll : s.talk,
      child: LayoutBuilder(builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        final top = MediaQuery.paddingOf(context).top + 58;
        final Widget view = switch (pose) {
          'walk' => _walking(size, top),
          'standOut' => _standingOut(size, top),
          'stand' => _standRoom(size, top),
          'sleep' => _sleeping(size, top),
          'pajamas' => _whole(_poses['pajamas']!, size, top),
          'toBed' => _whole(_poses['toBed']!, size, top, blurFrom: 'assets/poses/pajamas.webp'),
          'wake' => _whole(_poses['wake']!, size, top, blurFrom: 'assets/poses/bedroom_sleeping.webp'),
          'talk' => _whole(_poses['talk']!, size, top, blurFrom: 'assets/poses/stand.webp'),
          _ => _whole(_poses[pose]!, size, top),
        };
        return Stack(fit: StackFit.expand, children: [
          // Pose changes: a soft fade with a slight rise, like she's moving.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 900),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: ScaleTransition(scale: Tween(begin: 0.965, end: 1.0).animate(a), alignment: Alignment.bottomCenter, child: child),
            ),
            child: KeyedSubtree(key: ValueKey('$pose-${s.place}'), child: view),
          ),
          if (night) const IgnorePointer(child: ColoredBox(color: Color(0x30000010))),
          // Her mode colour, glowing a little more while she talks.
          IgnorePointer(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 500),
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, 0.1),
                  radius: 0.95,
                  colors: [s.glow.withValues(alpha: s.speaking ? 0.28 : 0.14), Colors.transparent],
                ),
                backgroundBlendMode: BlendMode.screen,
              ),
            ),
          ),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.12, 0.75, 1],
                  colors: [Color(0x99070610), Colors.transparent, Colors.transparent, Color(0x88070610)],
                ),
              ),
            ),
          ),
        ]);
      }),
    );
  }

  /// A whole picture (Yura + room) placed below the top buttons, centred on her,
  /// with a soft blurred copy of the room around it.
  Widget _whole(_Pose p, Size size, double top, {String? blurFrom}) {
    final areaH = p.fill > 0 ? (size.height - top) * p.fill : min(size.height - top, size.width * p.h / p.w * 1.18);
    final areaTop = top + (size.height - top - areaH) * 0.45;
    final centre = alignFor(p.focus, p.w, p.h, size.width, areaH);
    Widget pic() => Image.asset(p.asset,
        fit: BoxFit.cover, alignment: Alignment(centre, 0), width: double.infinity, height: double.infinity, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox.shrink());
    return Stack(fit: StackFit.expand, children: [
      // The blurred surroundings use a still picture (cheaper than blurring a moving one).
      RepaintBoundary(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Opacity(
            opacity: 0.7,
            child: blurFrom == null ? pic() : Image.asset(blurFrom, fit: BoxFit.cover, alignment: Alignment(centre, 0), width: double.infinity, height: double.infinity),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: areaTop,
        height: areaH,
        child: AnimatedBuilder(
          animation: _breath,
          builder: (_, child) => Transform.scale(scale: 1 + 0.006 * Curves.easeInOut.transform(_breath.value), alignment: Alignment.bottomCenter, child: child),
          child: ShaderMask(
            shaderCallback: (r) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
              stops: [0, 0.07, 0.93, 1],
            ).createShader(r),
            blendMode: BlendMode.dstIn,
            child: pic(),
          ),
        ),
      ),
    ]);
  }

  /// Standing in her room: the room picture, with her drawn on top so her
  /// hair and skirt can move softly.
  Widget _standRoom(Size size, double top) {
    final p = _poses['stand']!;
    final areaH = size.height - top;
    final centre = alignFor(p.focus, p.w, p.h, size.width, areaH);
    final scale = max(size.width / p.w, areaH / p.h);
    final w = p.w * scale, h = p.h * scale;
    final rect = Rect.fromLTWH((size.width - w) * (centre + 1) / 2, (areaH - h) / 2, w, h);
    return Stack(fit: StackFit.expand, children: [
      RepaintBoundary(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Opacity(opacity: 0.7, child: Image.asset('assets/poses/stand_room.webp', fit: BoxFit.cover, alignment: Alignment(centre, 0))),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: top,
        height: areaH,
        child: ShaderMask(
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
            stops: [0, 0.07, 0.95, 1],
          ).createShader(r),
          blendMode: BlendMode.dstIn,
          child: ClipRect(
            child: Stack(children: [
              Positioned.fromRect(rect: rect, child: Image.asset('assets/poses/stand_room.webp', fit: BoxFit.fill, gaplessPlayback: true)),
              Positioned.fromRect(
                rect: rect,
                child: AnimatedBuilder(
                  animation: _breath,
                  builder: (_, child) => Transform.scale(scale: 1 + 0.006 * Curves.easeInOut.transform(_breath.value), alignment: Alignment.bottomCenter, child: child),
                  child: const SwayImage(asset: 'assets/poses/stand_cut.webp'),
                ),
              ),
            ]),
          ),
        ),
      ),
    ]);
  }

  /// Asleep in bed: a dim room, slow breathing, little z's floating up.
  Widget _sleeping(Size size, double top) {
    return Stack(fit: StackFit.expand, children: [
      _whole(_poses['sleep']!, size, top, blurFrom: 'assets/poses/bedroom_sleeping.webp'),
      const IgnorePointer(child: ColoredBox(color: Color(0x40000010))),
      IgnorePointer(
        child: AnimatedBuilder(
          animation: _scroll,
          builder: (_, _) {
            final t = _scroll.value * 30; // seconds
            return Stack(children: [
              for (var i = 0; i < 3; i++)
                () {
                  final k = ((t / 3 + i / 3) % 1); // each z rises for 3 s
                  return Positioned(
                    left: size.width * 0.42 + k * 40 + i * 6,
                    top: size.height * 0.46 - k * 90,
                    child: Opacity(
                      opacity: (sin(k * pi)).clamp(0.0, 1.0) * 0.85,
                      child: Text('z', style: TextStyle(fontSize: 18 + k * 16 + i * 2, fontWeight: FontWeight.w700, color: const Color(0xFFD9C8FF), shadows: [Shadow(color: s.glow, blurRadius: 12)])),
                    ),
                  );
                }(),
            ]);
          },
        ),
      ),
    ]);
  }

  /// The place behind her: her room's long floor, or the park/café picture.
  ({String asset, double w, double h, bool darken}) _backdrop() {
    if (s.place == 'room') return (asset: _roomPath.asset, w: _roomPath.w, h: _roomPath.h, darken: false);
    final pic = (places[s.place] ?? places['room']!).picture(s.time);
    return (asset: pic.asset, w: 1672, h: 941, darken: pic.darken);
  }

  /// Walking: the place slides past while she walks in the middle.
  Widget _walking(Size size, double top) {
    final b = _backdrop();
    final scale = size.height / b.h;
    final tileW = b.w * scale;
    Widget tile(bool flip) => SizedBox(
          width: tileW,
          height: size.height,
          child: Transform.flip(
            flipX: flip,
            child: Image.asset(b.asset, fit: BoxFit.cover, gaplessPlayback: true,
                color: b.darken ? const Color(0x66000014) : null, colorBlendMode: b.darken ? BlendMode.darken : null),
          ),
        );
    // Her size: from just below the buttons to near the bottom.
    final herH = (size.height - top) * 0.82;
    final herScale = herH / (_walkLoop.bottom - _walkLoop.top);
    final feetY = size.height * 0.96;
    // The floor moves at her walking speed (about half her height per two steps).
    final speed = herH * 0.42;
    return Stack(fit: StackFit.expand, clipBehavior: Clip.hardEdge, children: [
      // Endless floor: picture, mirrored picture, picture… scrolling left.
      AnimatedBuilder(
        animation: _scroll,
        builder: (_, _) {
          final period = tileW * 2;
          final x = -((_scroll.value * 30 * speed) % period);
          return Stack(clipBehavior: Clip.hardEdge, children: [
            for (var i = 0; i < 4; i++) Positioned(left: x + i * tileW, top: 0, child: tile(i.isOdd)),
          ]);
        },
      ),
      // A soft shadow under her feet.
      Positioned(
        left: size.width / 2 - herH * 0.11,
        top: feetY - 10,
        width: herH * 0.24,
        height: 20,
        child: const DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(colors: [Color(0x88000000), Colors.transparent]))),
      ),
      // Her real walking animation (a 1-second loop, two steps).
      Positioned(
        left: size.width / 2 - _walkLoop.cx * herScale,
        top: feetY - _walkLoop.bottom * herScale,
        width: _walkLoop.w * herScale,
        height: _walkLoop.h * herScale,
        child: Image.asset(_walkLoop.asset, fit: BoxFit.fill, gaplessPlayback: true),
      ),
    ]);
  }

  /// Standing in front of a place (park or café).
  Widget _standingOut(Size size, double top) {
    final b = _backdrop();
    final herH = (size.height - top) * 0.92;
    final herScale = herH / (_standCut.bottom - _standCut.top);
    final feetY = size.height * 0.985;
    return Stack(fit: StackFit.expand, children: [
      Image.asset(b.asset, fit: BoxFit.cover, gaplessPlayback: true,
          color: b.darken ? const Color(0x66000014) : null, colorBlendMode: b.darken ? BlendMode.darken : null),
      Positioned(
        left: size.width / 2 - 70,
        top: feetY - 14,
        width: 140,
        height: 24,
        child: const DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(colors: [Color(0x99000000), Colors.transparent]))),
      ),
      AnimatedBuilder(
        animation: _breath,
        builder: (_, child) => Positioned(
          left: size.width / 2 - _standCut.cx * herScale,
          top: feetY - _standCut.bottom * herScale,
          width: _standCut.w * herScale,
          height: _standCut.h * herScale,
          child: Transform.scale(scale: 1 + 0.006 * Curves.easeInOut.transform(_breath.value), alignment: Alignment.bottomCenter, child: child),
        ),
        child: const SwayImage(asset: 'assets/poses/stand_cut.webp'),
      ),
    ]);
  }
}

