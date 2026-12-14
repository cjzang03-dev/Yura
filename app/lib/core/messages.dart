// Hiro's chat messages: who wrote (from the phone's notifications, once he
// allows it), and messages Yura writes for him. She never sends anything until
// he says yes, and only the message itself goes out, never "tell Karma…".

/// One new message the phone showed.
typedef ChatMsg = ({int id, String app, String who, String group, String text, DateTime time, bool canReply});

ChatMsg chatMsgFrom(Map m) => (
      id: (m['id'] as num?)?.toInt() ?? -1,
      app: '${m['app'] ?? ''}',
      who: '${m['who'] ?? ''}',
      group: '${m['group'] ?? ''}',
      text: '${m['text'] ?? ''}',
      time: DateTime.fromMillisecondsSinceEpoch((m['time'] as num?)?.toInt() ?? 0),
      canReply: m['canReply'] == true,
    );

/// A message waiting for Hiro's "yes".
/// how: 'reply' (through the notification), 'typed' (written in the chat box,
/// Send is tapped on yes), 'open' (he opens the chat, then says "type it"),
/// 'call' (text is the number; she rings on yes).
class Draft {
  final String how, app, who, text;
  final int msgId;
  final DateTime at;
  Draft(this.how, this.app, this.who, this.text, {this.msgId = -1, DateTime? at}) : at = at ?? DateTime.now();
  Draft typed() => Draft('typed', app, who, text, at: DateTime.now());
  bool get fresh => DateTime.now().difference(at) < const Duration(minutes: 5);

  /// What she says/shows before sending: the exact words that will go out.
  String get confirm => how == 'tap' ? 'Press “$text”?' : how == 'call' ? 'Call $who?' : '${who.isEmpty ? 'Message' : 'To $who'}${app.isEmpty ? '' : ' on $app'}: “$text” Send it?';
}

/// Only the words for the other person. Takes away "tell Karma (that)",
/// "message Sonam on WhatsApp:", "say", quotes and her own name, in case the
/// brain (or the speech) left them in.
String cleanMessage(String text, String who) {
  var t = text.trim();
  final name = RegExp.escape(who.trim());
  final person = '(?:$name)';
  final app = r'(?:\s+(?:on|in|through|via)\s+(?:whatsapp|messenger|instagram|insta|telegram|sms|text|messages|viber|wechat|line|snapchat|gmail|email))?';
  final lead = RegExp(
    r"^(?:(?:hey|hi|ok|okay)\s+)?(?:yura|eura|ura)?[,\s]*(?:please\s+|can you\s+|could you\s+)?"
    r"(?:tell|message|msg|text|whatsapp|send(?:\s+(?:a\s+)?(?:message|msg|text))?(?:\s+to)?|reply(?:\s+to)?|write(?:\s+to)?|say(?:\s+to)?|ask)\s+"
    "$person$app"
    r"(?:\s+(?:that|saying|and say|to say|and tell (?:him|her|them)))?\s*[:,\-–]?\s*",
    caseSensitive: false,
  );
  for (var i = 0; i < 3; i++) {
    final u = (name.isEmpty ? t : t.replaceFirst(lead, '')).replaceFirst(RegExp(r'^(?:say|write|type)(?:\s+that)?\s*[:,]\s*', caseSensitive: false), '').trim();
    if (u == t) break;
    t = u;
  }
  // Surrounding quotes.
  t = t.replaceAll(RegExp(r'^["“”‘’' "'" r']+|["“”‘’' "'" r']+$'), '').trim();
  return t;
}

/// The newest message from [who] (any app, or [app] if he named one).
ChatMsg? latestFrom(List<ChatMsg> all, String who, {String app = '', bool needReply = false}) {
  final w = who.trim().toLowerCase();
  if (w.isEmpty) return null;
  final a = appName(app);
  for (final m in all.reversed) {
    if (needReply && !m.canReply) continue;
    if (a.isNotEmpty && m.app.toLowerCase() != a.toLowerCase()) continue;
    final n = m.who.toLowerCase(), g = m.group.toLowerCase();
    final first = n.split(RegExp(r'\s+')).first;
    if (n == w || first == w || n.contains(w) || (g.isNotEmpty && g == w)) return m;
  }
  return null;
}

/// "whatsapp", "insta", "text" → the app's name as the phone shows it ('' if none).
String appName(String app) {
  final a = app.trim().toLowerCase();
  if (a.isEmpty || a == 'any') return '';
  if (a.contains('whatsapp') || a == 'wa') return 'WhatsApp';
  if (a.contains('messenger') || a == 'facebook' || a == 'fb') return 'Messenger';
  if (a.contains('insta')) return 'Instagram';
  if (a.contains('telegram')) return 'Telegram';
  if (a == 'sms' || a == 'text' || a.contains('message')) return 'Messages';
  if (a.contains('gmail') || a.contains('mail')) return 'Gmail';
  if (a.contains('viber')) return 'Viber';
  if (a.contains('wechat')) return 'WeChat';
  if (a.contains('snap')) return 'Snapchat';
  return app.trim();
}

/// He asks about his messages, so she may look at them (only then).
bool asksAboutMessages(String said) => RegExp(
      r"\b(messages?|msgs?|texts?|texted|mails?|e-?mails?|inbox|whatsapp|messenger|telegram|insta(gram)? dm|dms?|notifications?|who (wrote|messaged|texted)|what did \S+(?: \S+)? (say|write|send|ask)|read (it|them|that)|reply|answer (him|her|them|\S+)|anyone (write|message|text))\b",
      caseSensitive: false,
    ).hasMatch(said);

/// The newest messages, as lines for her brain (only when he asked).
String messagesForBrain(List<ChatMsg> all, DateTime now) {
  final recent = all.where((m) => now.difference(m.time) < const Duration(hours: 24)).toList();
  if (recent.isEmpty) return 'NEW MESSAGES: none since Yura started looking.';
  final last = recent.skip(recent.length > 15 ? recent.length - 15 : 0);
  String two(int n) => n.toString().padLeft(2, '0');
  return 'NEW MESSAGES on his phone (oldest first; he asked, so you may read them to him):\n${last.map((m) => '- ${two(m.time.hour)}:${two(m.time.minute)} ${m.app} · ${m.who}${m.group.isEmpty ? '' : ' (in ${m.group})'}: ${m.text}${m.canReply ? '' : ' [no reply button]'}').join('\n')}';
}

/// Buttons that send, pay, delete or post something: pressed only after his "yes".
bool riskyButton(String label) => RegExp(
      r'\b(send|post|share|publish|upload|pay|payment|buy|order|purchase|checkout|transfer|delete|remove|erase|unfollow|block|report|call|confirm|submit|log ?out|sign ?out|uninstall|reset|accept|allow)\b',
      caseSensitive: false,
    ).hasMatch(label);

/// Who it's from, for her lines: "Karma on WhatsApp", "Karma in Family".
String messageFrom(ChatMsg m) {
  final who = m.group.isNotEmpty && m.group != m.who ? '${m.who} in ${m.group}' : m.who;
  return m.app == 'Gmail' || m.app == 'Outlook' ? 'an email from $who' : '$who on ${m.app}';
}

/// A code (OTP, PIN…): never read aloud.
bool secretCode(String t) => RegExp(r'\b(otp|code|passcode|password|pin|verification|verify)\b', caseSensitive: false).hasMatch(t) && RegExp(r'\b\d{4,8}\b').hasMatch(t);

/// She reads new messages aloud (his phone may not be in his hand): [intro]
/// (who, in her words), then their words (the last few; a long one cut
/// short), then whether he wants to reply.
({String line, bool long}) readAloudLine(List<ChatMsg> ms, String intro) {
  final m = ms.last;
  final texts = [for (final x in ms.skip(ms.length > 3 ? ms.length - 3 : 0)) x.text.trim()].where((t) => t.isNotEmpty).toList();
  if (texts.any(secretCode)) return (line: '$intro a security code. I won\'t read codes out loud 🔒', long: false);
  if (texts.isEmpty) return (line: '$intro a photo or voice note, I think.', long: false);
  var words = texts.join(' … ');
  final long = words.length > 220;
  if (long) {
    final cut = words.lastIndexOf(' ', 190);
    words = '${words.substring(0, cut > 60 ? cut : 190)}…';
  }
  return (line: '$intro “$words”${long ? ' It\'s a long one: say "read it all".' : ''}${m.canReply ? ' Want to reply?' : ''}', long: long);
}

/// What she says when a message arrives: the name only (never the text,
/// people may be around).
String announceLine(ChatMsg m, int count) {
  final more = count > 1 ? ' ($count messages)' : '';
  if (m.app == 'Gmail' || m.app == 'Outlook') return 'Hiro, new email from ${m.who}$more.';
  if (m.group.isNotEmpty && m.group != m.who) return 'Hiro, ${m.who} wrote in ${m.group}$more.';
  return 'Hiro, ${m.who} messaged you on ${m.app}$more.';
}

final yesSend = RegExp(r"^(?:yes|yeah|yep|yup|ya|yah|ok|okay|sure|send|send it|send it now|yes send(?: it)?|go ahead|do it|correct|right|that'?s right|perfect|good|yes please)$");
final noSend = RegExp(r"^(?:no|nope|nah|cancel|cancel it|don'?t send(?: it)?|do not send|stop|wait|never ?mind|delete it|leave it|not now)$");
final typeIt = RegExp(r"^(?:type it|type the message|write it|write the message|type|ok type it|now type it|type it now|i opened it|it'?s open)$");
/// "type: I'm coming" / "type I'm coming" → the words to write in the open chat.
String? typeWords(String said) {
  final m = RegExp(r"^(?:(?:hey |ok )?yura[, ]+)?(?:please )?(?:type|write)(?: this)?(?: in (?:the|this) chat)?(?:\s*[:,]\s*|\s+)(.+)$", caseSensitive: false).firstMatch(said.trim());
  final w = m?.group(1)?.trim();
  if (w == null || w.split(' ').length < 2 || RegExp(r'^(?:it|the message|a message|an? (?:email|message) to)\b', caseSensitive: false).hasMatch(w)) return null;
  return w;
}
