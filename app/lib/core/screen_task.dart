// Doing a whole task in his apps, step by step (like a person would): she
// reads the screen, picks ONE next step, does it, looks again… She shows each
// step, stops when he says "stop", and anything that sends, pays, posts or
// deletes waits for his "yes".

/// The words a button may go by: "the heart" is the like button, "the plus"
/// makes a new post… The words he said come first.
List<String> tapNames(String said) {
  final x = said.toLowerCase().replaceFirst(RegExp(r'^(?:the|a|that|this|my)\s+'), '').replaceFirst(RegExp(r'\s+(?:button|tab|icon|sign|symbol)$'), '').trim();
  const alt = {
    'heart': ['like', 'love'],
    'heart icon': ['like'],
    'magnifier': ['search'],
    'magnifying glass': ['search'],
    'search icon': ['search'],
    'plus': ['create', 'new post', 'new', 'add'],
    '+': ['create', 'new post', 'new', 'add'],
    'three dots': ['more options', 'more', 'menu', 'options'],
    'dots': ['more options', 'more', 'menu'],
    'menu': ['more options', 'more', 'navigation'],
    'house': ['home'],
    'messages': ['direct', 'messenger', 'inbox', 'chats', 'message'],
    'dm': ['direct', 'messenger', 'messages', 'inbox'],
    'dms': ['direct', 'messenger', 'messages', 'inbox'],
    'inbox': ['direct', 'messages', 'messenger'],
    'my profile': ['profile', 'your profile'],
    'profile': ['your profile', 'account', 'me'],
    'comments': ['comment'],
    'bell': ['notifications', 'activity'],
    'notifications': ['activity', 'bell'],
    'reel': ['reels'],
    'shorts': ['short'],
    'mic': ['voice', 'microphone', 'voice search'],
    'microphone': ['voice', 'mic', 'voice search'],
    'camera': ['camera', 'photo'],
    // YouTube
    'short': ['shorts'],
    'subscriptions': ['subscriptions', 'subs'],
    'subs': ['subscriptions'],
    'library': ['library', 'your library', 'you'],
    'my library': ['library', 'your library', 'you'],
    'history': ['history', 'watch history'],
    'downloads': ['downloads', 'downloaded'],
    'liked videos': ['liked videos', 'liked'],
    // WhatsApp, Telegram, Messenger
    'status': ['updates', 'status', 'stories'],
    'updates': ['status', 'updates'],
    'chats': ['chats', 'messages'],
    'calls': ['calls', 'call'],
    'groups': ['groups', 'communities'],
    'communities': ['communities', 'groups'],
    'new chat': ['new chat', 'compose', 'new message'],
    // Instagram, Facebook, TikTok
    'explore': ['search and explore', 'explore', 'search'],
    'stories': ['your story', 'stories', 'story'],
    'story': ['your story', 'stories', 'story'],
    'for you': ['for you', 'home'],
    'following': ['following'],
    'friends': ['friends'],
    'marketplace': ['marketplace'],
    'videos': ['video', 'videos', 'watch', 'reels'],
    'video': ['video', 'videos', 'watch', 'reels'],
    'watch': ['video', 'watch', 'reels'],
    'saved': ['saved', 'bookmarks'],
    // Gmail, Chrome, Maps, Spotify, Play Store
    'compose': ['compose', 'new message', 'write'],
    'sent': ['sent'],
    'new tab': ['new tab', 'add tab'],
    'tabs': ['tabs', 'switch tabs'],
    'directions': ['directions', 'route'],
    'my apps': ['manage apps', 'my apps'],
    'updates page': ['updates', 'manage apps'],
    'playlists': ['playlists', 'your library'],
    'liked songs': ['liked songs'],
    'arrow': ['back', 'navigate up'],
    'back arrow': ['back', 'navigate up'],
  };
  return {x, ...?alt[x]}.toList();
}

/// Did he ask about what's on his screen ("what's this?", "read this",
/// "reply to this post")? Then the words on his screen go to her brain.
bool asksAboutScreen(String t) => RegExp(
      r"\b(this (?:post|video|reel|page|message|chat|comment|article|picture|photo|screen|app|one|thing|word|song)|on (?:my|the) screen|what(?:'s| is) this|what am i (?:looking at|seeing)|read (?:this|it|that)(?: for me| to me| out)?|what does (?:it|this) say|explain this|translate this|summari[sz]e this|reply to (?:this|that|him|her)|answer (?:this|that))\b",
      caseSensitive: false,
    ).hasMatch(t);

/// The rules for each step (her brain answers with one line).
const taskRules = 'You operate Hiro\'s Android phone for him, one step at a time, like a careful person. '
    'You see the words on his screen: "[button] X" can be pressed, "[box] X" is a text box, other lines are text. '
    'Answer with exactly ONE line, one of:\n'
    'tap <the exact words of a [button] or text on screen>\n'
    'type <words to write in the box> (tap the box first if it is not open)\n'
    'scroll down | scroll up\n'
    'back\n'
    'open <app name>\n'
    'done <one short sentence for Hiro: what you did or found>\n'
    'ask <one short question for Hiro, when you need him to choose or something is unclear>\n'
    '"X icon" lines are buttons without words (named by the app), e.g. "like icon", "search icon": tap them by that name. '
    'Rules: only tap words that are on the screen now. If the goal is reached, answer done. '
    'If stuck after trying, answer done and say what blocked you. Never log in, pay, or change passwords.';

/// What to ask for the next step.
String taskPrompt(String goal, String app, String screen, List<String> steps) =>
    'GOAL (from Hiro): $goal\n'
    'APP ON SCREEN: ${app.isEmpty ? 'unknown' : app}\n'
    'STEPS SO FAR: ${steps.isEmpty ? 'none' : steps.join(' → ')}\n'
    'SCREEN NOW:\n${screen.isEmpty ? '(nothing readable)' : screen}\n'
    'Your one next step:';

/// Her answer → one step (verb + words). Unknown → done with her words.
({String verb, String arg}) parseStep(String raw) {
  final line = raw.trim().split('\n').map((l) => l.trim()).firstWhere((l) => l.isNotEmpty, orElse: () => '');
  final m = RegExp(r'^[*`"\-\s]*(tap|press|click|type|write|scroll|back|open|done|ask)\b[:\s]*(.*?)[`"*]*$', caseSensitive: false).firstMatch(line);
  if (m == null) return (verb: 'done', arg: line);
  var verb = m.group(1)!.toLowerCase();
  verb = const {'press': 'tap', 'click': 'tap', 'write': 'type'}[verb] ?? verb;
  var arg = m.group(2)!.trim();
  if (verb == 'tap') arg = arg.replaceAll(RegExp(r'^["“]|["”]$'), '').replaceAll(RegExp(r'^\[(?:button|box)\]\s*'), '').trim();
  if (verb == 'scroll') arg = arg.toLowerCase().startsWith('up') ? 'up' : 'down';
  return (verb: verb, arg: arg);
}
