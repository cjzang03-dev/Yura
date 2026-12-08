// "Hey Yura" in the background, using Picovoice Porcupine (free personal plan).
// Hiro trains the phrase "Hey Yura" in the Picovoice Console, downloads the
// Android .ppn file, and gives Yura his AccessKey. A small "Yura is listening"
// notification keeps her running while other apps are open.
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:porcupine_flutter/porcupine_error.dart';
import 'package:porcupine_flutter/porcupine_manager.dart';
import 'launcher.dart' show isAndroid;

@pragma('vm:entry-point')
void wakeServiceStart() => FlutterForegroundTask.setTaskHandler(_KeepAlive());

/// The service only keeps Yura's process alive with microphone access;
/// the listening itself runs in the app.
class _KeepAlive extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}
  @override
  void onRepeatEvent(DateTime timestamp) {}
  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

class WakeWord {
  PorcupineManager? _m;
  bool running = false, paused = false;
  String problem = '';

  Future<bool> start({required String accessKey, required String keywordPath, required VoidCallback onWake}) async {
    if (!isAndroid || accessKey.isEmpty || keywordPath.isEmpty) return false;
    await stop();
    try {
      await _service(true);
      _m = await PorcupineManager.fromKeywordPaths(accessKey, [keywordPath], (_) => onWake(), sensitivities: [0.72], errorCallback: (PorcupineException e) {
        problem = e.message ?? '$e';
      });
      await _m!.start();
      running = true;
      paused = false;
      problem = '';
      return true;
    } on PorcupineException catch (e) {
      problem = e.message ?? '$e';
    } catch (e) {
      problem = '$e';
    }
    running = false;
    await _service(false);
    return false;
  }

  /// Let the microphone go while Yura listens to Hiro properly.
  Future<void> pause() async {
    if (!running || paused) return;
    paused = true;
    try {
      await _m?.stop();
    } catch (_) {}
  }

  Future<void> resume() async {
    if (!running || !paused) return;
    paused = false;
    try {
      await _m?.start();
    } catch (e) {
      problem = '$e';
    }
  }

  Future<void> stop() async {
    running = false;
    paused = false;
    try {
      await _m?.stop();
      await _m?.delete();
    } catch (_) {}
    _m = null;
    await _service(false);
  }

  Future<void> _service(bool on) async {
    try {
      if (on) {
        FlutterForegroundTask.init(
          androidNotificationOptions: AndroidNotificationOptions(
            channelId: 'yura_listening',
            channelName: 'Yura listening',
            channelDescription: 'Shows while Yura listens for "Hey Yura".',
          ),
          iosNotificationOptions: const IOSNotificationOptions(),
          foregroundTaskOptions: ForegroundTaskOptions(eventAction: ForegroundTaskEventAction.nothing(), allowWakeLock: true),
        );
        if (await FlutterForegroundTask.isRunningService) return;
        await FlutterForegroundTask.startService(
          serviceTypes: [ForegroundServiceTypes.microphone],
          notificationTitle: 'Yura is listening 💜',
          notificationText: 'Say "Hey Yura" anytime.',
          callback: wakeServiceStart,
        );
      } else if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    } catch (_) {}
  }
}
