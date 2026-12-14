// Messages: only the real words go out, never "tell Karma…", and nothing is
// sent before Hiro says yes.
import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/messages.dart';

void main() {
  test('only the message itself goes to the person', () {
    expect(cleanMessage("I'll be late.", 'Karma'), "I'll be late.");
    expect(cleanMessage("tell Karma I'll be late", 'Karma'), "I'll be late");
    expect(cleanMessage('Tell Karma that the meeting is at 3', 'Karma'), 'the meeting is at 3');
    expect(cleanMessage('message Sonam on WhatsApp: happy birthday!', 'Sonam'), 'happy birthday!');
    expect(cleanMessage('Yura, text Pema saying where are you', 'Pema'), 'where are you');
    expect(cleanMessage('send a message to Karma: call me', 'Karma'), 'call me');
    expect(cleanMessage('"See you at 7"', 'Karma'), 'See you at 7');
    expect(cleanMessage('say: ok', 'Karma'), 'ok');
    // A real message that just mentions someone else stays as it is.
    expect(cleanMessage('Tell Sonam I said hi', 'Karma'), 'Tell Sonam I said hi');
    expect(cleanMessage('Tell me when you arrive', ''), 'Tell me when you arrive');
    expect(cleanMessage('Karma is coming too', 'Karma'), 'Karma is coming too');
  });

  test('finding who wrote', () {
    final now = DateTime(2026, 12, 12, 10);
    final all = <ChatMsg>[
      (id: 1, app: 'WhatsApp', who: 'Karma Dorji', group: '', text: 'are you coming?', time: now, canReply: true),
      (id: 2, app: 'Messenger', who: 'Sonam', group: '', text: 'hi', time: now, canReply: true),
      (id: 3, app: 'Gmail', who: 'Bank of Bhutan', group: '', text: 'Your statement', time: now, canReply: false),
    ];
    expect(latestFrom(all, 'karma')?.id, 1);
    expect(latestFrom(all, 'Sonam', app: 'whatsapp'), isNull);
    expect(latestFrom(all, 'Sonam', app: 'messenger')?.id, 2);
    expect(latestFrom(all, 'bank', needReply: true), isNull);
    expect(messagesForBrain(all, now), contains('WhatsApp · Karma Dorji: are you coming?'));
    expect(announceLine(all[0], 1), 'Hiro, Karma Dorji messaged you on WhatsApp.');
    expect(announceLine(all[2], 2), 'Hiro, new email from Bank of Bhutan (2 messages).');
    expect(announceLine(all[0], 1), isNot(contains('coming'))); // never the text out loud
  });

  test('yes, no, type it, and asking about messages', () {
    for (final t in ['yes', 'yes send it', 'send it', 'ok', 'go ahead']) {
      expect(yesSend.hasMatch(t), isTrue, reason: t);
    }
    for (final t in ['no', "don't send", 'cancel', 'wait']) {
      expect(noSend.hasMatch(t), isTrue, reason: t);
    }
    expect(yesSend.hasMatch('yes I am coming'), isFalse);
    expect(typeIt.hasMatch('type it'), isTrue);
    expect(typeWords("Yura, type: I'm on my way"), "I'm on my way");
    expect(typeWords('type I will call you later'), 'I will call you later');
    expect(typeWords('type it'), isNull);
    expect(typeWords('typing is hard'), isNull);
    expect(asksAboutMessages('any new messages?'), isTrue);
    expect(asksAboutMessages('what did Karma say'), isTrue);
    expect(asksAboutMessages('read my emails'), isTrue);
    expect(asksAboutMessages('what time is it'), isFalse);
    final d = Draft('typed', 'WhatsApp', 'Karma', "I'll be late.");
    expect(d.confirm, 'To Karma on WhatsApp: “I\'ll be late.” Send it?');
    expect(d.fresh, isTrue);
    expect(appName('insta'), 'Instagram');
    expect(appName('sms'), 'Messages');
    expect(appName('any'), '');
  });

  test('calls wait for his yes', () {
    final d = Draft('call', '', 'Mom', '97517123456');
    expect(d.confirm, 'Call Mom?');
    expect(yesSend.hasMatch('yes'), isTrue);
  });
  test('she reads new messages aloud (never codes), and asks before risky buttons', () {
    ChatMsg msg(String t, {bool reply = true}) => (id: 1, app: 'WhatsApp', who: 'Karma', group: '', text: t, time: DateTime(2026), canReply: reply);
    expect(messageFrom(msg('hi')), 'Karma on WhatsApp');
    final r = readAloudLine([msg('Are you coming?')], 'Hiro, Karma wrote:');
    expect(r.line, 'Hiro, Karma wrote: “Are you coming?” Want to reply?');
    expect(readAloudLine([msg('Your OTP is 482913')], 'Hiro, Bank says:').line, contains("won't read codes"));
    final long = readAloudLine([msg('word ' * 80)], 'Hiro, Karma wrote:');
    expect(long.long, isTrue);
    expect(long.line, contains('read it all'));
    expect(readAloudLine([msg('a'), msg('b'), msg('c'), msg('d')], 'X:').line, contains('b … c … d'));
    expect(riskyButton('Send'), isTrue);
    expect(riskyButton('Pay now'), isTrue);
    expect(riskyButton('Reels'), isFalse);
    expect(riskyButton('Search'), isFalse);
    expect(Draft('tap', '', '', 'Send').confirm, 'Press “Send”?');
  });
}
