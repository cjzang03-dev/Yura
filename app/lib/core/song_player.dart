// Music inside Yura: songs saved on Hiro's phone play right here (no other
// app opens), shuffled, one after another. They go quiet while she listens or
// talks, and "pause", "next", "previous", "play" work by voice.
import 'dart:async';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

typedef Song = ({int id, String title, String artist, String path});

String songName(Song s) => s.artist.isNotEmpty && s.artist != '<unknown>' ? '${s.title} · ${s.artist}' : s.title;

class SongPlayer {
  AudioPlayer? _p;
  List<Song> _queue = [];
  int _i = 0;
  bool playing = false, _ducked = false;
  int _fails = 0;
  /// Something changed (a new song, paused, stopped).
  VoidCallback? onChange;

  /// Has songs to play or resume.
  bool get active => _queue.isNotEmpty;
  Song? get current => _queue.isEmpty ? null : _queue[_i];

  AudioPlayer get _player {
    if (_p != null) return _p!;
    final p = AudioPlayer(playerId: 'yura_music');
    // No audio focus: her own voice must not stop the music (it only gets quieter).
    unawaited(p.setAudioContext(AudioContext(
      android: const AudioContextAndroid(contentType: AndroidContentType.music, usageType: AndroidUsageType.media, audioFocus: AndroidAudioFocus.none),
    )).catchError((_) {}));
    p.onPlayerComplete.listen((_) => next());
    return _p = p;
  }

  /// Plays these songs (shuffled). False if none of them could be opened.
  /// [then]: more songs to keep playing after these (shuffled).
  Future<bool> play(List<Song> songs, {bool shuffle = true, List<Song> then = const []}) async {
    final list = songs.where((s) => s.path.isNotEmpty).toList();
    if (shuffle) list.shuffle(Random());
    final more = then.where((s) => s.path.isNotEmpty && !list.any((x) => x.id == s.id)).toList()..shuffle(Random());
    list.addAll(more);
    if (list.isEmpty) return false;
    _queue = list.take(200).toList();
    _i = 0;
    _fails = 0;
    return _start();
  }

  Future<bool> _start() async {
    while (_queue.isNotEmpty && _fails < 3) {
      try {
        await _player.stop();
        await _player.setVolume(_ducked ? 0.25 : 1);
        await _player.play(DeviceFileSource(_queue[_i].path));
        playing = true;
        _fails = 0;
        onChange?.call();
        return true;
      } catch (_) {
        _fails++; // this file couldn't be opened: try the next one
        _queue.removeAt(_i);
        if (_i >= _queue.length) _i = 0;
      }
    }
    playing = false;
    _queue = [];
    onChange?.call();
    return false;
  }

  Future<void> next() async {
    if (_queue.isEmpty) return;
    _i = (_i + 1) % _queue.length;
    await _start();
  }

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    _i = (_i - 1 + _queue.length) % _queue.length;
    await _start();
  }

  Future<void> pause() async {
    if (!playing) return;
    playing = false;
    try {
      await _player.pause();
    } catch (_) {}
    onChange?.call();
  }

  Future<void> resume() async {
    if (_queue.isEmpty || playing) return;
    try {
      await _player.resume();
      playing = true;
    } catch (_) {
      await _start();
    }
    onChange?.call();
  }

  Future<void> stop() async {
    playing = false;
    _queue = [];
    try {
      await _p?.stop();
    } catch (_) {}
    onChange?.call();
  }

  bool _held = false;

  /// Paused while she listens to Hiro (so she hears him clearly), then back on.
  Future<void> hold(bool on) async {
    if (on) {
      if (!playing || _held) return;
      _held = true;
      try {
        await _p?.pause();
      } catch (_) {}
    } else {
      if (!_held) return;
      _held = false;
      try {
        await _p?.resume();
      } catch (_) {}
    }
  }

  /// Quieter while she listens or talks.
  Future<void> duck(bool on) async {
    if (_ducked == on) return;
    _ducked = on;
    if (_p == null) return;
    try {
      await _p!.setVolume(on ? 0.25 : 1);
    } catch (_) {}
  }
}

/// The one music player.
final songPlayer = SongPlayer();

/// Words that don't name a song ("play THE song perfect BY ed sheeran").
const _filler = {
  'the', 'a', 'an', 'song', 'songs', 'music', 'track', 'by', 'from', 'of', 'please', 'me', 'my', 'called', 'named', 'some', //
  'that', 'this', 'for', 'again', 'one', 'now', 'yura', 'hey', 'can', 'you', 'us', 'play', 'name', 'titled', 'singer', 'sung',
};

String _plain(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ') // "(Official Audio)"
    .replaceAll(RegExp(r'\.(mp3|m4a|wav|ogg|flac|aac)$'), '')
    .replaceAll(RegExp(r'[^a-z0-9ༀ-࿿]+'), ' ')
    .trim();

bool _close(String a, String b) {
  if (a == b || (a.length >= 3 && b.startsWith(a))) return true;
  if (a.length < 4 || (a.length - b.length).abs() > 1) return false;
  // One letter wrong, missing or extra.
  var i = 0, j = 0, diff = 0;
  while (i < a.length && j < b.length) {
    if (a[i] == b[j]) {
      i++;
      j++;
      continue;
    }
    if (++diff > 1) return false;
    if (a.length > b.length) {
      i++;
    } else if (b.length > a.length) {
      j++;
    } else {
      i++;
      j++;
    }
  }
  return diff + (a.length - i) + (b.length - j) <= 1;
}

/// Songs that match what he asked for, best first: the song's name first,
/// then the singer's songs. Empty when it isn't on his phone.
List<Song> matchSongs(List<Song> all, String query) {
  final words = _plain(query).split(' ').where((w) => w.isNotEmpty && !_filler.contains(w)).toList();
  if (words.isEmpty) return [];
  final scored = <(Song, int)>[];
  for (final s in all) {
    final title = _plain(s.title).split(' ');
    final artist = _plain(s.artist).split(' ');
    var inTitle = 0, inArtist = 0;
    for (final w in words) {
      if (title.any((t) => _close(w, t))) {
        inTitle++;
      } else if (artist.any((t) => _close(w, t))) {
        inArtist++;
      }
    }
    // Written together or apart ("kuzu zangpo" = "kuzuzangpo").
    final joined = words.join();
    final together = joined.length >= 4 && (_plain(s.title).replaceAll(' ', '').contains(joined) || _plain(s.artist).replaceAll(' ', '').contains(joined));
    if (inTitle + inArtist < words.length && !together) continue; // every word must be there
    final exact = _plain(s.title) == words.join(' ') || _plain(s.title).replaceAll(' ', '') == joined ? 100 : 0;
    scored.add((s, exact + (together ? 15 : 0) + inTitle * 10 + inArtist));
  }
  scored.sort((a, b) => b.$2.compareTo(a.$2));
  // The same song saved twice (same name and singer) counts once.
  final seen = <String>{};
  return [
    for (final x in scored)
      if (seen.add('${_plain(x.$1.title)}|${_plain(x.$1.artist)}')) x.$1,
  ];
}

/// Other singers' songs with the same name as the first match
/// ("Perfect" by Ed Sheeran and "Perfect" by Simple Plan).
List<Song> sameName(List<Song> matches) {
  if (matches.length < 2) return [];
  final t = _plain(matches.first.title);
  return [for (final s in matches.skip(1)) if (_plain(s.title) == t) s];
}

String singerOf(Song s) => s.artist.isNotEmpty && s.artist != '<unknown>' ? s.artist : 'another singer';

/// The song name closest to what he asked for, when nothing matched
/// ("Did you mean ...?"). Null if nothing is close.
Song? closestSong(List<Song> all, String query) {
  final words = _plain(query).split(' ').where((w) => w.isNotEmpty && !_filler.contains(w)).toList();
  if (words.isEmpty) return null;
  Song? best;
  var bestScore = 0.0;
  for (final s in all) {
    final title = _plain(s.title).split(' ');
    final hit = words.where((w) => title.any((t) => _close(w, t) || (w.length >= 4 && t.length >= 4 && (t.contains(w) || w.contains(t))))).length;
    final score = hit / words.length;
    if (score > bestScore) {
      bestScore = score;
      best = s;
    }
  }
  return bestScore >= 0.5 ? best : null;
}
