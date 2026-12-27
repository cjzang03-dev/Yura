import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/screen_task.dart';
import 'package:yura/core/util.dart';

void main() {
  test('one step at a time', () {
    expect(parseStep('tap Reels'), (verb: 'tap', arg: 'Reels'));
    expect(parseStep('press "[button] Search"'), (verb: 'tap', arg: 'Search'));
    expect(parseStep('Scroll down'), (verb: 'scroll', arg: 'down'));
    expect(parseStep('type hello Karma'), (verb: 'type', arg: 'hello Karma'));
    expect(parseStep('done Liked Karma\'s last post 💙'), (verb: 'done', arg: 'Liked Karma\'s last post 💙'));
    expect(parseStep('\nback\n'), (verb: 'back', arg: ''));
    expect(parseStep('I think we are done').verb, 'done');
    expect(taskPrompt('like it', 'Instagram', '[button] Like', []), contains('[button] Like'));
  });

  test('when he asks about his screen', () {
    expect(asksAboutScreen("what's this?"), isTrue);
    expect(asksAboutScreen('reply to this post'), isTrue);
    expect(asksAboutScreen('read this for me'), isTrue);
    expect(asksAboutScreen('play some music'), isFalse);
    expect(asksAboutScreen('this is fun'), isFalse);
  });

  test('buttons go by the names he uses', () {
    expect(tapNames('the heart'), ['heart', 'like', 'love']);
    expect(tapNames('the plus button'), contains('create'));
    expect(tapNames('Reels'), ['reels']);
    expect(tapNames('three dots'), contains('more options'));
  });

  test('"open Insta and open Reels": the app, then the button', () {
    expect(appThenButton('open insta and open reels'), [(app: 'insta', button: 'reels')]);
    expect(appThenButton('open instagram and go to the reels tab'), [(app: 'instagram', button: 'reels')]);
    expect(appThenButton('open insta then reels'), [(app: 'insta', button: 'reels')]);
    expect(appThenButton('open reels on insta'), [(app: 'insta', button: 'reels')]);
    expect(appThenButton('open insta reels'), [(app: 'insta', button: 'reels')]);
    expect(appThenButton('open whatsapp and go to calls'), [(app: 'whatsapp', button: 'calls')]);
    expect(appThenButton('open youtube and search lofi'), isEmpty); // a bigger task: her brain does it
  });

  test('every app, by the names people use', () {
    expect(appNickname('insta'), 'instagram');
    expect(appNickname('FB'), 'facebook');
    expect(appNickname('tik tok'), 'tiktok');
    expect(appNickname('whats app'), 'whatsapp');
    expect(appNickname('YouTube'), 'youtube');
    expect(appThenButton('open youtube shorts'), [(app: 'youtube', button: 'shorts')]);
    expect(appThenButton('open whatsapp and go to status'), [(app: 'whatsapp', button: 'status')]);
    expect(appThenButton('open facebook and open marketplace'), [(app: 'facebook', button: 'marketplace')]);
    expect(appThenButton('open spotify and go to your library'), [(app: 'spotify', button: 'your library')]);
    expect(tapNames('status'), contains('updates')); // WhatsApp renamed Status to Updates
    expect(tapNames('library'), contains('you')); // YouTube's library is now "You"
  });
}
