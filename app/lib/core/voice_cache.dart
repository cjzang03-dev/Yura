// Her natural voice for short lines she says often ("Next!", "Torch on",
// "Okay, Hiro") is kept on the phone, so saying them again costs none of
// the free daily voice limit. Only short lines; the oldest go first.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

class VoiceCache {
  final Future<Directory> Function() _dir;
  final int maxFiles;
  VoiceCache(this._dir, {this.maxFiles = 300});

  /// Only short lines are worth keeping: long replies are rarely said twice.
  static bool worthKeeping(String text) => text.trim().length <= 120;

  static String keyOf(String voice, String mood, String text) =>
      sha1.convert(utf8.encode('$voice|$mood|${text.trim().toLowerCase()}')).toString();

  Future<File> _file(String key) async {
    final d = await _dir();
    if (!await d.exists()) await d.create(recursive: true);
    return File('${d.path}/$key.wav');
  }

  Future<Uint8List?> get(String voice, String mood, String text) async {
    if (!worthKeeping(text)) return null;
    try {
      final f = await _file(keyOf(voice, mood, text));
      if (!await f.exists()) return null;
      await f.setLastModified(DateTime.now()); // recently used stays longer
      return await f.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> put(String voice, String mood, String text, Uint8List wav) async {
    if (!worthKeeping(text) || wav.length < 100) return;
    try {
      final f = await _file(keyOf(voice, mood, text));
      await f.writeAsBytes(wav, flush: true);
      final all = (await f.parent.list().toList()).whereType<File>().toList();
      if (all.length > maxFiles) {
        all.sort((a, b) => a.statSync().modified.compareTo(b.statSync().modified));
        for (final old in all.take(all.length - maxFiles)) {
          await old.delete();
        }
      }
    } catch (_) {}
  }
}
