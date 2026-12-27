import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/abilities.dart';
import 'package:yura/core/song_player.dart';
import 'package:yura/core/util.dart';
import 'package:yura/core/own_lines.dart';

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

  test('camera mode: many ways to say on, off, open and close', () {
    String? on(String t) => cameraCommand(quickText(t), cameraOn: true);
    String? off(String t) => cameraCommand(quickText(t), cameraOn: false);
    for (final t in ['Turn on comments', 'Yura, tell me what you see', 'be my guide', 'Keep an eye out for cool stuff',
        'start commenting', 'comment on everything', 'describe what you see', 'talk about what you see', 'guide me please',
        'Comment on.', 'Yura, comment on', 'Comments on', 'Common on', 'Come on.', 'Comments', 'turn on the comment', 'Commend on']) {
      expect(on(t), 'comments on', reason: t);
    }
    for (final t in ['Stop commenting', 'be quiet', 'shh', 'turn off comments', "don't comment", 'enough talking',
        'I don\'t need your commentary', 'quiet please', 'mute the comments', 'Comment off', 'Common off', 'No comments']) {
      expect(on(t), 'comments off', reason: t);
    }
    for (final t in ['close the camera', 'exit camera mode', 'turn off the camera', 'camera off', 'no more camera']) {
      expect(on(t), 'close', reason: t);
      expect(off(t), isNull, reason: t);
    }
    for (final t in ['open the camera', 'Yura, look at this!', 'let me show you something', 'camera mode', 'see what I see']) {
      expect(off(t), 'open', reason: t);
    }
    for (final t in ['what is this', 'hello yura', 'did you see this news about the football match yesterday', 'how are you today']) {
      expect(on(t), isNull, reason: t);
      expect(off(t), isNull, reason: t);
    }
  });

  test('quick commands understand polite and casual ways to say them', () {
    String? m(String t) => musicCommand(quickText(t));
    for (final t in ['Can you skip this song please', 'next song please', 'play the next song', 'I want another song', 'change it', "I don't like this one", 'skip it yura', 'give me a different song']) {
      expect(m(t), 'next', reason: t);
    }
    for (final t in ['stop the music please', 'pause it', 'turn off the music', 'music off']) {
      expect(m(t), 'pause', reason: t);
    }
    for (final t in ['continue the music', 'play it again', 'resume please', 'music on']) {
      expect(m(t), 'play', reason: t);
    }
    for (final t in ['go back to the last song', 'previous one please', 'back one song']) {
      expect(m(t), 'previous', reason: t);
    }
    expect(m('what is the next song in this album about'), isNull);
    expect(volumeCommand(quickText('louder please')), 'up');
    expect(volumeCommand(quickText('Yura, turn the volume down')), 'down');
    expect(volumeCommand(quickText('too loud')), 'down');
    expect(volumeCommand(quickText('how loud is a jet')), isNull);
    expect(torchCommand(quickText('turn on the flashlight please')), isTrue);
    expect(torchCommand(quickText("it's dark")), isTrue);
    expect(torchCommand(quickText('torch off')), isFalse);
    expect(torchCommand(quickText('the light in my room is nice')), isNull);
  });

  test('her first little reaction fits what he said', () {
    String? r(String t) => reactionKind(t); // what he said, as heard
    expect(r('Yura?'), 'name');
    expect(r('hey yura'), 'name');
    expect(r('what time is it in Tokyo?'), 'think');
    expect(r('how do I cook ema datshi'), 'think');
    expect(r('set an alarm for 6 am'), 'okay');
    expect(r('remind me to call mom at 5'), 'okay');
    expect(r("I'm so tired today"), 'soft');
    expect(r('I have a headache'), 'soft');
    expect(r('guess what, I passed my exam'), 'surprise');
    expect(r('I went to the market with Karma this morning'), 'listen');
    // No sound: the action or her answer is the reaction.
    for (final t in ['next song', 'play Coldplay', 'turn on the torch', 'louder', 'open YouTube', 'hello yura', 'good morning', 'thank you', 'close the camera', 'tell me what you see', 'ok']) {
      expect(r(t), isNull, reason: t);
    }
    // Every kind of reaction has a moment for her to write her own sounds.
    for (final t in ['Yura?', 'what is this?', 'set an alarm', "I'm tired", 'guess what', 'I went to the market today']) {
      expect(ownSounds.containsKey(r(t)), isTrue, reason: t);
    }
  });

  test('every way of turning the camera off closes it', () {
    for (final t in ['turn off the camera', 'off the camera', 'Yura, off the camera', 'turn it off', 'switch it off', 'close it', 'camera close',
        'turn off the camra', 'off the kamra', 'turn the camera off', 'shut down the camera', 'stop the camera', 'exit camera', 'close the cam']) {
      expect(cameraCommand(quickText(t), cameraOn: true), 'close', reason: t);
    }
    // Camera closed: these don't open or close anything.
    expect(cameraCommand(quickText('turn it off'), cameraOn: false), isNull);
    expect(cameraCommand(quickText('off the camera'), cameraOn: false), isNull);
  });

  test('switching, closing and phone buttons by voice', () {
    String? k(String t) => appCommand(t)?.kind;
    for (final t in ['switch to WhatsApp', 'swap to insta', 'go to YouTube', 'take me to Messenger', 'bring up Facebook', 'open WhatsApp', 'Yura, switch to the Instagram app please']) {
      expect(k(t), 'switch', reason: t);
    }
    expect(appCommand('swap to insta')!.name, 'insta');
    for (final t in ['switch back', 'go back to the last app', 'previous app', 'swap back']) {
      expect(k(t), 'last', reason: t);
    }
    expect(appCommand('close Instagram')!.name, 'instagram');
    expect(appCommand('close it')!.name, '');
    for (final t in ['close all apps', 'clear all', 'close all the background apps']) {
      expect(k(t), 'closeAll', reason: t);
    }
    expect(k('show recent apps'), 'recents');
    expect(k('go home'), 'home');
    expect(k('go back'), 'back');
    // Not apps: her places, the camera, music, modes.
    for (final t in ['go to the garden', 'go to the cafe', 'close the camera', 'go to sleep', 'stop the music', 'switch to dark mode', 'close the door', 'go back a song']) {
      expect(k(t), isNull, reason: t);
    }
  });

  test('her screens and "Yura, stop" by voice', () {
    for (final (t, want) in [
      ('open the chat', 'chat'), ('show me my tasks', 'today'), ('open today', 'today'), ('open settings', 'settings'),
      ('close the chat', 'close'), ('close settings', 'close'), ('open youtube', null), ('close the camera', null),
    ]) {
      expect(screenCommand(quickText(t)), want, reason: t);
    }
    expect(stopCall('Yura, stop.'), isTrue);
    expect(stopCall('Wait Yura'), isTrue);
    expect(stopCall('Stop the music'), isFalse); // no name: her own words don't count
    expect(stopCall('Yura, you look great'), isFalse);
  });
  test('small things she does even when unsure it was his voice', () {
    for (final ok in ['Yura next', 'scroll', 'go back', 'Yura, like it', 'pause', 'volume up', 'keep scrolling', 'stop', 'previous reel', 'go to the previous reel', 'like this reel', 'make it louder', 'keep scrolling every 10 seconds']) {
      expect(harmlessCommand(ok), isTrue, reason: ok);
    }
    for (final no in ['call mom', 'send a message to Dorji', 'open settings', 'turn off only my voice', 'next to the door delete my notes']) {
      expect(harmlessCommand(no), isFalse, reason: no);
    }
  });
  test('Wi-Fi and data by voice', () {
    expect(netCommand('turn on wifi'), (what: 'wifi', on: true));
    expect(netCommand('turn off mobile data'), (what: 'data', on: false));
    expect(netCommand('wi-fi off'), (what: 'wifi', on: false));
    expect(netCommand('switch the data on'), (what: 'data', on: true));
    expect(netCommand('disable wifi'), (what: 'wifi', on: false));
    expect(netCommand('turn off data and turn on wifi'), isNull); // two at once: the brain
    expect(netCommand('what is wifi'), isNull);
  });
  test('songs in any language: "phool" finds फूल, and "fool" (how the ears may write it)', () {
    Song song(String t, [String a = '']) => (id: t.length, title: t, artist: a, path: '');
    final all = [song('फूल', 'Arijit Singh'), song('Perfect', 'Ed Sheeran'), song('Kuzuzangpo La')];
    expect(devanagariToLatin('फूल'), 'phoola');
    expect(matchSongs(all, 'phool').first.title, 'फूल');
    expect(matchSongs(all, 'the music phool').first.title, 'फूल');
    expect(matchSongs(all, 'phul').first.title, 'फूल');
    expect(matchSongs(all, 'perfect').first.title, 'Perfect');
    expect(matchSongs(all, 'kuzuzangpo').first.title, 'Kuzuzangpo La');
    expect(matchSongs(all, 'arijit').first.title, 'फूल');
  });

  test('how he really says things', () {
    expect(quickText('stop it, Yura'), 'stop it');
    expect(quickText('Yura, Yura, are you there'), 'are you there');
    expect(playRequest('play the song phool'), 'phool');
    expect(playRequest('play the music called Phool'), 'phool');
    expect(playRequest('play music'), 'music');
    expect(playRequest('play the song'), isNull);
  });
}
