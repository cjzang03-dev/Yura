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
        alignment: OverlayAlignment.bottomCenter,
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

  Stream<dynamic> get events => FlutterOverlayWindow.overlayListener;
}
