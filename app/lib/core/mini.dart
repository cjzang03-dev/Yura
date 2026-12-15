// Controls tiny Yura (the overlay) from the main app.
import 'dart:async';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'launcher.dart' show isAndroid;

class Mini {
  String _last = '';
  String lastError = '';

  Future<bool> permitted() async {
    if (!isAndroid) return false;
    try {
      return await FlutterOverlayWindow.isPermissionGranted();
    } catch (_) {
      return false;
    }
  }

  /// Opens Android's "Display over other apps" page; true once allowed.
  Future<bool> askPermission() async {
    if (!isAndroid) return false;
    try {
      return await FlutterOverlayWindow.requestPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Where she starts (dp from the top-left): bottom middle of the screen.
  OverlayPosition? start;

  Future<void> show() async {
    if (!await permitted()) {
      lastError = 'Yura isn\'t allowed to "Display over other apps" yet.';
      return;
    }
    try {
      if (await FlutterOverlayWindow.isActive()) return;
      _last = '';
      await FlutterOverlayWindow.showOverlay(
        width: 96,
        height: 140,
        alignment: OverlayAlignment.topLeft,
        startPosition: start,
        enableDrag: true,
        positionGravity: PositionGravity.none, // she stays exactly where Hiro puts her
        visibility: NotificationVisibility.visibilityPublic,
        overlayTitle: 'Yura is here 💜',
        overlayContent: 'Tap tiny Yura to talk. Long-press her to hide.',
      );
      lastError = '';
    } catch (e) {
      lastError = '$e';
    }
  }

  Future<void> hide() async {
    try {
      if (await FlutterOverlayWindow.isActive()) await FlutterOverlayWindow.closeOverlay();
    } catch (_) {}
  }

  /// idle, listen, think, talk, sleep
  Future<void> pose(String p) async {
    if (p == _last) return;
    _last = p;
    try {
      if (await FlutterOverlayWindow.isActive()) await FlutterOverlayWindow.shareData({'pose': p});
    } catch (_) {}
  }

  /// Which kind of app is open now (home, video, social, private, other).
  Future<void> app(String kind, {String pkg = '', ({double x, double y})? spot}) async {
    try {
      if (await FlutterOverlayWindow.isActive()) {
        await FlutterOverlayWindow.shareData({
          'kind': kind,
          'pkg': pkg,
          if (spot != null) 'spot': {'x': spot.x, 'y': spot.y},
        });
      }
    } catch (_) {}
  }

  /// Battery, music, weather and time, so tiny Yura can react.
  Future<void> mood(Map<String, Object> m) async {
    try {
      if (await FlutterOverlayWindow.isActive()) await FlutterOverlayWindow.shareData({'mood': m});
    } catch (_) {}
  }

  /// Tiny Yura runs to the middle and pushes the reel (next/back), or taps it (like/pause).
  Future<void> reel(String kind) async {
    try {
      if (await FlutterOverlayWindow.isActive()) await FlutterOverlayWindow.shareData({'reel': kind});
    } catch (_) {}
  }

  Completer<void>? _arrive;

  /// She says she's at the button (from her 'there' message).
  void arrived() {
    if (_arrive?.isCompleted == false) _arrive!.complete();
  }

  /// Tiny Yura hops to the button at ([x], [y]) (screen dp) and reaches for
  /// it; returns once she's there (or soon anyway), so the real press
  /// happens right under her hands.
  Future<void> point(double x, double y) async {
    try {
      if (!await FlutterOverlayWindow.isActive()) return;
      _arrive = Completer<void>();
      await FlutterOverlayWindow.shareData({'point': {'x': x, 'y': y}});
      await _arrive!.future.timeout(const Duration(milliseconds: 1900), onTimeout: () {});
    } catch (_) {}
  }

  /// A speech bubble over tiny Yura.
  /// [ms]: how long the bubble stays (default: by length).
  Future<void> say(String text, {int? ms}) async {
    try {
      if (await FlutterOverlayWindow.isActive()) await FlutterOverlayWindow.shareData({'say': text, 'ms': ?ms});
    } catch (_) {}
  }

  Stream<dynamic> get events => FlutterOverlayWindow.overlayListener;
}
