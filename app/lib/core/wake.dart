// "Hey Yura" in the background, using the phone's own speech recognition
// (no key needed). Yura keeps listening quietly and wakes when she hears her
// name. A small "Yura is listening" notification keeps her running while other
// apps are open.
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'launcher.dart' show isAndroid;
import 'name_ear.dart';
import 'util.dart';
import 'voice.dart';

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
  bool running = false, paused = false;
  String problem = '';
  int _run = 0;
  Voice? _voice;
  Future<void> Function()? _beforeListen;

  /// busy: true while she's listening to Hiro, thinking or talking (her own
  /// voice saying "Yura" mustn't wake her).
  NameEar? _ear;
  /// Using Groq's ears (no beeps) rather than the phone's speech recognition.
  bool get quiet => _ear != null;

  /// [check]: Groq's ears for short sounds (no beeps). Without it, the
  /// phone's own speech recognition listens (it beeps on many phones).
  Future<bool> start({
    required Voice voice,
    required String lang,
    required VoidCallback onWake,
    required void Function(String) onCommand,
    required bool Function() busy,
    Future<void> Function()? beforeListen,
    Future<String?> Function(Uint8List wav)? check,
    bool Function()? openTalk,
    Future<bool> Function(Uint8List pcm)? isHim,
    bool Function()? talking,
    Future<void> Function()? onStop,
    Future<bool> Function(Uint8List pcm, double clearDb)? notHim,
    void Function(String said)? onStranger,
  }) async {
    if (!isAndroid) return false;
    await stop();
    _voice = voice;
    await _service(true);
    running = true;
    paused = false;
    problem = '';
    _beforeListen = beforeListen;
    if (check != null) {
      final ear = NameEar(
        check: check,
        hasName: saysName,
        // (Right after they talked, he doesn't need her name.)
        openTalk: openTalk,
        isHim: isHim,
        busy: () => paused || busy(),
        found: (said) => saysName(said) ? _act(said, onWake, onCommand) : onCommand(said.trim()),
        talking: talking,
        onStop: onStop,
        notHim: notHim,
        onStranger: onStranger,
      );
      if (await ear.start()) {
        _ear = ear;
        return true;
      }
      problem = ear.problem; // couldn't open the mic this way: the phone listens instead
    }
    unawaited(_loop(++_run, voice, lang, onWake, onCommand, busy));
    return true;
  }

  /// He said her name: just "Yura" → she listens; with more → she does it.
  void _act(String said, VoidCallback onWake, void Function(String) onCommand) {
    // Groq writes "Hey, Yura." with commas: make it "Hey Yura".
    said = said.trim().replaceAllMapped(RegExp(r'\b(hey|hi|ok|okay|oi)[,!.]+\s*', caseSensitive: false), (m) => '${m[1]} ');
    final rest = afterName(said);
    final before = beforeName(said);
    if (before.isNotEmpty) {
      onCommand(said.trim()); // "Good morning Yura", "thanks Yura": she answers that
    } else if (rest.replaceAll(RegExp(r'[^a-z0-9]', caseSensitive: false), '').isNotEmpty) {
      onCommand('Yura, $rest'); // "Yura, open YouTube": said it all in one breath
    } else {
      onWake(); // just "Yura" / "Hey Yura": she listens
    }
  }

  Future<void> _loop(int run, Voice voice, String lang, VoidCallback onWake, void Function(String) onCommand, bool Function() busy) async {
    var errors = 0;
    while (running && run == _run) {
      if (paused || busy()) {
        await Future.delayed(const Duration(milliseconds: 600));
        continue;
      }
      await _beforeListen?.call(); // no beep while she waits for her name
      var found = false;
      var said = '';
      String? err;
      await voice.listen(
        lang: lang,
        quiet: true,
        onPartial: (t) {
          said = t;
          if (!found && saysName(t) && !paused && !busy()) {
            found = true;
            // Give him a moment to finish ("Hey Yura, hide"), then stop.
            Future.delayed(const Duration(milliseconds: 1300), () => voice.stopListening());
          }
        },
        onError: (e) => err = e,
      );
      if (!running || run != _run) break;
      if (found && !paused && !busy()) {
        errors = 0;
        final rest = afterName(said);
        final before = beforeName(said);
        if (before.isNotEmpty) {
          onCommand(said.trim()); // "Good morning Yura", "thanks Yura": she answers that
        } else if (rest.isNotEmpty) {
          onCommand('Yura, $rest'); // "Yura, open YouTube": said it all in one breath
        } else {
          onWake(); // just "Yura" / "Hey Yura": she dings and listens
        }
        await Future.delayed(const Duration(milliseconds: 1500));
        continue;
      }
      if (err != null && !err!.contains('no_match') && !err!.contains('speech_timeout')) {
        errors++;
        problem = err!;
      } else {
        errors = 0;
        problem = '';
      }
      // Errors (mic busy in another app, no internet): rest a little longer each time.
      await Future.delayed(Duration(milliseconds: errors == 0 ? 250 : (1500 * errors).clamp(1500, 15000)));
    }
  }

  /// Let the microphone go while Yura listens to Hiro properly.
  DateTime pausedAt = DateTime(2000);

  Future<void> pause() async {
    if (!running || paused) return;
    paused = true;
    pausedAt = DateTime.now();
    // Let go of the microphone right away, so her proper listening can use it.
    await _ear?.stop();
    await _voice?.stopListening();
    await Future.delayed(const Duration(milliseconds: 120));
  }

  Future<void> resume() async {
    if (!running || !paused) return;
    paused = false;
    if (_ear != null && !await _ear!.start()) problem = _ear!.problem;
  }

  /// Still hearing? A microphone taken by another app (a call, a voice note,
  /// the camera) or stopped by the phone is opened again.
  Future<void> heal() async {
    final ear = _ear;
    if (!running || paused || ear == null) return;
    if (ear.running && DateTime.now().difference(ear.lastSound) < const Duration(seconds: 8)) return;
    await ear.stop();
    if (!await ear.start()) problem = ear.problem;
  }

  Future<void> stop() async {
    final was = running;
    running = false;
    paused = false;
    _run++;
    await _ear?.stop();
    _ear = null;
    if (was) await _voice?.stopListening();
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
          notificationTitle: 'Yura is listening 💙',
          notificationText: 'Say "Hey Yura" anytime.',
          callback: wakeServiceStart,
        );
      } else if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    } catch (_) {}
  }
}
