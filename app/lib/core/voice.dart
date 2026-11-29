// Yura's voice (text-to-speech) and ears (speech recognition), using the
// device's own free speech engines (Google on Android, Microsoft on Windows).
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'util.dart';

// Mood changes the speed and pitch chosen in Settings.
const _moods = {
  'neutral': (1.0, 1.0), 'happy': (1.05, 1.08), 'laugh': (1.08, 1.12), 'tease': (1.02, 1.06),
  'gentle': (0.9, 0.96), 'serious': (0.95, 0.9), 'thinking': (0.95, 1.0), 'sleepy': (0.85, 0.94),
};

class Voice {
  final _tts = FlutterTts();
  final _stt = SpeechToText();
  bool _sttReady = false;
  bool speaking = false;
  int _token = 0;
  Completer<void>? _done;

  /// Called on each spoken word (for lip movement), and when speaking starts/stops.
  VoidCallback? onWord;
  ValueChanged<bool>? onSpeaking;

  Future<void> init() async {
    try {
      await _tts.awaitSpeakCompletion(true);
      _tts.setStartHandler(() => _setSpeaking(true));
      _tts.setCompletionHandler(_finish);
      _tts.setCancelHandler(_finish);
      _tts.setErrorHandler((_) => _finish());
      _tts.setProgressHandler((_, _, _, _) => onWord?.call());
    } catch (_) {/* speech not available */}
  }

  void _setSpeaking(bool v) {
    if (speaking == v) return;
    speaking = v;
    onSpeaking?.call(v);
  }

  void _finish() {
    _setSpeaking(false);
    if (_done != null && !_done!.isCompleted) _done!.complete();
  }

  /// English voices on this device: [{name, locale}]
  Future<List<Map<String, String>>> voices() async {
    try {
      final list = (await _tts.getVoices as List?) ?? const [];
      return list
          .map((v) => Map<String, String>.from((v as Map).map((k, val) => MapEntry('$k', '$val'))))
          .where((v) => (v['locale'] ?? '').toLowerCase().startsWith('en'))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> stop() async {
    _token++;
    try {
      await _tts.stop();
    } catch (_) {}
    _finish();
  }

  /// Speaks; completes when done or stopped.
  Future<void> speak(String text, {String voice = '', double rate = 1, double pitch = 1.1, String mood = 'neutral'}) async {
    await stop();
    final clean = pronounce(speakable(text));
    if (clean.isEmpty) return;
    final my = ++_token;
    final m = _moods[mood] ?? _moods['neutral']!;
    // Android/Windows treat 0.5 as normal speed; the web treats 1.0 as normal.
    final base = kIsWeb ? 1.0 : 0.5;
    try {
      if (voice.isNotEmpty) {
        final match = (await voices()).where((v) => v['name'] == voice).firstOrNull;
        if (match != null) await _tts.setVoice({'name': match['name']!, 'locale': match['locale']!});
      } else {
        await _tts.setLanguage('en-US');
      }
      await _tts.setSpeechRate((base * rate * m.$1).clamp(0.1, kIsWeb ? 2.0 : 1.0));
      await _tts.setPitch((pitch * m.$2).clamp(0.5, 2.0));
      if (my != _token) return;
      _done = Completer<void>();
      _setSpeaking(true);
      await _tts.speak(clean);
      // Some engines return before finishing; wait for the completion handler (with a safety limit).
      await _done!.future.timeout(Duration(milliseconds: 4000 + clean.length * 110), onTimeout: () {});
    } catch (_) {/* no voice on this device */}
    if (my == _token) _finish();
  }

  /* ---------- listening ---------- */
  bool get listening => _stt.isListening;

  Future<bool> _ensureStt(void Function(String) onError) async {
    if (_sttReady) return true;
    try {
      _sttReady = await _stt.initialize(onError: (e) => onError(e.errorMsg));
    } catch (_) {
      _sttReady = false;
    }
    return _sttReady;
  }

  /// Listens once. onPartial gets live text; returns the final text ("" if nothing).
  /// onDevice: use the phone's offline speech pack (no internet needed).
  Future<String> listen({String lang = 'en-US', bool onDevice = false, required ValueChanged<String> onPartial, required void Function(String) onError}) async {
    if (!await _ensureStt(onError)) {
      onError('unavailable');
      return '';
    }
    await stop();
    final done = Completer<String>();
    var last = '';
    await _stt.listen(
      listenOptions: SpeechListenOptions(
        localeId: lang.replaceAll('-', '_'),
        partialResults: true,
        onDevice: onDevice,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
        pauseFor: const Duration(seconds: 3),
        listenFor: const Duration(seconds: 30),
      ),
      onResult: (r) {
        last = r.recognizedWords;
        onPartial(last);
        if (r.finalResult && !done.isCompleted) done.complete(last);
      },
    );
    // Also finish when the engine stops by itself.
    Timer.periodic(const Duration(milliseconds: 300), (t) {
      if (!_stt.isListening && !done.isCompleted) {
        t.cancel();
        Future.delayed(const Duration(milliseconds: 400), () {
          if (!done.isCompleted) done.complete(last);
        });
      } else if (done.isCompleted) {
        t.cancel();
      }
    });
    return done.future;
  }

  Future<void> stopListening() async {
    try {
      await _stt.stop();
    } catch (_) {}
  }
}
