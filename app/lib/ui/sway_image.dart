// Draws one of Yura's cut-out pictures with gentle movement (hair and skirt),
// using a small GPU effect. Falls back to a still picture if the effect can't load.
import 'dart:async';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

class SwayImage extends StatefulWidget {
  final String asset;
  final double walk; // 0 standing .. 1 walking
  final double hairSide; // 0 hair both sides, 1 hair flowing behind
  final Animation<double>? phase; // step cycle while walking
  const SwayImage({super.key, required this.asset, this.walk = 0, this.hairSide = 0, this.phase});
  @override
  State<SwayImage> createState() => _SwayImageState();
}

class _SwayImageState extends State<SwayImage> with SingleTickerProviderStateMixin {
  static Future<ui.FragmentProgram?>? _program;
  ui.FragmentShader? _shader;
  ui.Image? _image;
  late final Ticker _ticker;
  final _time = ValueNotifier<double>(0);
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _program ??= ui.FragmentProgram.fromAsset('shaders/sway.frag').then<ui.FragmentProgram?>((p) => p).catchError((_) => null);
    _program!.then((p) {
      if (mounted && p != null) setState(() => _shader = p.fragmentShader());
    });
    _load();
    // About 30 frames a second is plenty for soft movement (and kinder to the battery).
    _ticker = createTicker((d) {
      if (d - _last >= const Duration(milliseconds: 33)) {
        _last = d;
        _time.value = d.inMilliseconds / 1000;
      }
    })
      ..start();
  }

  void _load() {
    final stream = AssetImage(widget.asset).resolve(ImageConfiguration.empty);
    late final ImageStreamListener l;
    l = ImageStreamListener((info, _) {
      if (mounted) setState(() => _image = info.image);
      stream.removeListener(l);
    }, onError: (_, _) => stream.removeListener(l));
    stream.addListener(l);
  }

  @override
  void didUpdateWidget(SwayImage old) {
    super.didUpdateWidget(old);
    if (old.asset != widget.asset) _load();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_shader == null || _image == null) return Image.asset(widget.asset, fit: BoxFit.fill, gaplessPlayback: true);
    return CustomPaint(
      painter: _SwayPainter(_shader!, _image!, _time, widget.walk, widget.hairSide, widget.phase),
      size: Size.infinite,
    );
  }
}

class _SwayPainter extends CustomPainter {
  final ui.FragmentShader shader;
  final ui.Image image;
  final ValueNotifier<double> time;
  final double walk, hairSide;
  final Animation<double>? phase;
  _SwayPainter(this.shader, this.image, this.time, this.walk, this.hairSide, this.phase) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, time.value)
      ..setFloat(3, walk)
      ..setFloat(4, phase?.value ?? 0)
      ..setFloat(5, hairSide)
      ..setImageSampler(0, image);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_SwayPainter old) => old.image != image || old.walk != walk || old.hairSide != hairSide;
}
