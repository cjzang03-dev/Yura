// Camera mode: Yura stands at the bottom of the live camera view, like she's
// out with Hiro. She sees the camera picture only when he talks to her (or,
// if he turns comments on, now and then by herself). Nothing is saved.

import 'dart:async';
import 'dart:io' show File;
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/scenes.dart' show outsideOutfit;
import 'theme.dart';

class CameraPage extends StatefulWidget {
  final YuraState s;
  const CameraPage({super.key, required this.s});

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  YuraState get s => widget.s;
  CameraController? _cam;
  String _problem = '';
  bool _looking = false; // the red dot: she's taking a look right now
  Timer? _tick;
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 3800))..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.cameraOn = true;
    s.cameraShot = _shot;
    s.closeCamera.addListener(_close);
    _start();
    _tick = Timer.periodic(const Duration(seconds: 5), (_) => s.cameraTick());
  }

  Future<void> _start() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        setState(() => _problem = 'No camera found on this phone.');
        return;
      }
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      final cam = CameraController(back, ResolutionPreset.medium, enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await cam.initialize();
      if (!mounted) {
        await cam.dispose();
        return;
      }
      setState(() => _cam = cam);
    } on CameraException catch (e) {
      setState(() => _problem = e.code.contains('Denied') || e.code.contains('denied')
          ? 'Yura needs camera permission for this. Allow it in the phone\'s Settings → Apps → Yura → Permissions.'
          : 'The camera didn\'t start (${e.code}).');
    } catch (e) {
      setState(() => _problem = 'The camera didn\'t start.');
    }
  }

  /// One picture of what the camera sees (kept in memory only).
  Future<Uint8List?> _shot() async {
    final cam = _cam;
    if (cam == null || !cam.value.isInitialized || cam.value.isTakingPicture) return null;
    if (mounted) setState(() => _looking = true);
    try {
      final f = await cam.takePicture();
      final bytes = await f.readAsBytes();
      unawaited(File(f.path).delete().then((_) {}, onError: (_) {})); // nothing is kept
      return bytes;
    } catch (_) {
      return null;
    } finally {
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => _looking = false);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Leaving the app closes camera mode: the camera never runs in the background.
    if (state == AppLifecycleState.paused && mounted) Navigator.of(context).maybePop();
  }

  void _close() {
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    s.closeCamera.removeListener(_close);
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _breath.dispose();
    s.cameraOn = false;
    s.cameraShot = null;
    s.cameraComments = false;
    _cam?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cam = _cam;
    final glow = s.glow;
    return Scaffold(
      backgroundColor: Colors.black,
      body: ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final live = s.listening || s.speaking;
          final words = s.speaking && s.caption.isNotEmpty ? s.caption : s.listening && s.partial.isNotEmpty ? s.partial : '';
          return Stack(fit: StackFit.expand, children: [
            // The world
            if (cam != null && cam.value.isInitialized)
              ClipRect(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: cam.value.previewSize?.height ?? 720,
                    height: cam.value.previewSize?.width ?? 1280,
                    child: CameraPreview(cam),
                  ),
                ),
              )
            else
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Text(_problem.isEmpty ? 'Opening the camera…' : _problem, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 15)),
                ),
              ),
            // Yura, standing with him
            Positioned(
              right: 0,
              bottom: 0,
              height: MediaQuery.of(context).size.height * 0.5,
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _breath,
                  builder: (_, child) => Transform.scale(
                    scale: 1 + 0.006 * Curves.easeInOut.transform(_breath.value) + (s.speaking ? 0.004 : 0),
                    alignment: Alignment.bottomCenter,
                    child: child,
                  ),
                  child: Image.asset(outsideOutfit(DateTime.now()), fit: BoxFit.contain, gaplessPlayback: true),
                ),
              ),
            ),
            // What she's saying / hearing
            if (words.isNotEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: MediaQuery.of(context).size.height * 0.5 + 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(14), border: Border.all(color: glow.withValues(alpha: 0.6))),
                  child: Text(words, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),
            // Top: close, "she's looking", comments on/off
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                child: Row(children: [
                  IconButton.filledTonal(tooltip: 'Close camera', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).maybePop()),
                  const SizedBox(width: 8),
                  AnimatedOpacity(
                    opacity: _looking ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(99)),
                      child: const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.circle, color: Colors.redAccent, size: 10),
                        SizedBox(width: 6),
                        Text('Yura is looking', style: TextStyle(color: Colors.white, fontSize: 12.5)),
                      ]),
                    ),
                  ),
                  const Spacer(),
                  FilterChip(
                    avatar: Icon(s.cameraComments ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 18),
                    label: Text(s.cameraComments ? 'Comments on' : 'Comments off'),
                    selected: s.cameraComments,
                    onSelected: s.setCameraComments,
                  ),
                ]),
              ),
            ),
            // Bottom left: talk / stop (or just say "Hey Yura")
            Positioned(
              left: 18,
              bottom: 28,
              child: SafeArea(
                child: FloatingActionButton(
                  heroTag: 'camtalk',
                  backgroundColor: live ? Colors.redAccent : glow,
                  foregroundColor: YuraColors.bg,
                  onPressed: live ? s.stopAll : s.talk,
                  child: Icon(live ? Icons.stop_rounded : Icons.mic_rounded),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
