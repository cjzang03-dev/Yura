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
  Future<bool> play(List<Song> songs) async {
    final list = songs.where((s) => s.path.isNotEmpty).toList()..shuffle(Random());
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
