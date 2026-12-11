import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/abilities.dart';
import 'package:yura/core/song_player.dart';
import 'package:yura/core/util.dart';

void main() {
  test('play requests go straight to music, without the brain', () {
    expect(playRequest('play coldplay'), 'coldplay');
    expect(playRequest('play some music'), 'music');
    expect(playRequest('play music'), 'music');
    expect(playRequest('can you play lofi for studying for me'), 'lofi for studying');
    expect(playRequest('please play perfect by ed sheeran'), 'perfect by ed sheeran');
    expect(playRequest('put on bhutanese songs'), 'bhutanese songs');
    expect(anySong('some music'), isTrue);
    expect(anySong('music'), isTrue);
    expect(playRequest('Play me a song. Play me a music please. Hey Yura, play me a music. Thank you.'), 'music');
    expect(playRequest('play me a music. hey yura, play me a music'), 'music');
    expect(playRequest('Hey Yura, play Coldplay. Thanks!'), 'coldplay');
    expect(playRequest('play me a song'), 'music');
    // not music
    expect(playRequest('play a game with me'), isNull);
    expect(playRequest('play rock paper scissors'), isNull);
    expect(playRequest('play the video'), isNull);
    expect(playRequest('play it'), isNull);
    expect(playRequest('what should i play'), isNull);
    expect(playRequest('i like to play football'), isNull);
  });

  test('she finds the song he names, even written a bit differently', () {
    Song s(int id, String t, String a) => (id: id, title: t, artist: a, path: '/m/$id.mp3');
    final all = [
      s(1, 'Perfect (Official Audio)', 'Ed Sheeran'),
      s(2, 'Shape of You', 'Ed Sheeran'),
      s(3, 'Yellow', 'Coldplay'),
      s(4, 'Viva La Vida', 'Coldplay'),
      s(5, 'Perfect Strangers', 'Jonas Blue'),
      s(6, 'kuzuzangpo_la_remix', '<unknown>'),
    ];
    expect(matchSongs(all, 'perfect').first.id, 1);
    expect(matchSongs(all, 'perfect by ed sheeran').map((x) => x.id), [1]);
    expect(matchSongs(all, 'the song yellow').first.id, 3);
    expect(matchSongs(all, 'viva la vidda').first.id, 4); // a small spelling slip
    expect(matchSongs(all, 'coldplay').map((x) => x.id).toSet(), {3, 4}); // the singer's songs
    expect(matchSongs(all, 'kuzuzangpo la').first.id, 6);
    expect(matchSongs(all, 'despacito'), isEmpty); // not in his songs
  });

  test('songs with the same name', () {
    Song s(int id, String t, String a) => (id: id, title: t, artist: a, path: '/m/$id.mp3');
    final all = [s(1, 'Perfect', 'Ed Sheeran'), s(2, 'Perfect', 'Simple Plan'), s(3, 'Perfect', 'Ed Sheeran'), s(4, 'Yellow', 'Coldplay')];
    final m = matchSongs(all, 'perfect');
    expect(m.length, 2); // the saved-twice copy counts once
    expect(sameName(m).map(singerOf), ['Simple Plan']);
    expect(matchSongs(all, 'perfect by simple plan').first.id, 2);
    expect(sameName(matchSongs(all, 'yellow')), isEmpty);
  });

  test('music commands in everyday words, with the dots speech-to-text adds', () {
    expect(quickText('Hey, Yura. Next song.'), 'next song');
    expect(quickText('Yura, change the song please.'), 'change the song');
    for (final t in ['next song', 'next', 'skip', 'skip this song', 'change the song', 'change song', 'change the music', 'another song', 'play another song', 'different song', 'play the next song', "i don't like this song"]) {
      expect(musicCommand(t), 'next', reason: t);
    }
    for (final t in ['pause', 'stop the music', 'stop', 'pause it']) {
      expect(musicCommand(t), 'pause', reason: t);
    }
    for (final t in ['previous song', 'go back', 'play the last song']) {
      expect(musicCommand(t), 'previous', reason: t);
    }
    expect(musicCommand('play perfect'), isNull);
    expect(musicCommand('switch to dark mode'), isNull);
    expect(playRequest(quickText('Play me a song. Play me a music please.')), 'music');
  });

  test('songs are found even said a bit differently', () {
    Song s(int id, String t, String a) => (id: id, title: t, artist: a, path: '/m/$id.mp3');
    final all = [s(1, 'Kuzuzangpo La', 'Ugyen'), s(2, 'Perfect', 'Ed Sheeran'), s(3, 'Tashi Delek Remix', '<unknown>')];
    expect(matchSongs(all, 'that song perfect').first.id, 2);
    expect(matchSongs(all, 'kuzu zangpo').first.id, 1);
    expect(matchSongs(all, 'tashi delek').first.id, 3);
    expect(closestSong(all, 'tashi delik song')?.id, 3);
    expect(closestSong(all, 'despacito'), isNull);
  });
}
