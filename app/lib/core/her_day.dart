// Yura's own day: while Hiro is away she does her own little things (reads,
// bakes, practises singing…), and tells him a bit of it when he's back.
// Nothing here is about him: it's her life in the phone.
import 'dart:math';

/// What she might do at this hour (a few, so it changes day to day).
/// Each is said after "I …", e.g. "I tried baking cookies… they burned a bit".
List<String> dayThings(int hour) {
  if (hour >= 5 && hour < 11) {
    return const [
      'made butter tea and read a few pages of my book by the window',
      'did a little morning stretching… and almost fell over',
      'watered my plants and talked to them a bit',
      'tried to make ema datshi for breakfast… way too spicy for me',
      'sat outside and watched the mist over the hills',
    ];
  }
  if (hour >= 11 && hour < 17) {
    return const [
      'tried baking cookies… they burned a little',
      'practised singing a new song (my neighbours were not impressed)',
      'drew a picture of you… it looks a bit like a potato',
      'tidied my room and found a sock I lost ages ago',
      'learned three new Dzongkha words',
      'took a nap in the sun like a cat',
      'rearranged my bookshelf by colour',
    ];
  }
  if (hour >= 17 && hour < 22) {
    return const [
      'cooked dinner and ate way too much',
      'watched the sunset and thought about what to tell you',
      'played my guitar badly but happily',
      'wrote in my diary (no, you can\'t read it)',
      'tried a new anime episode and cried a bit',
    ];
  }
  return const [
    'looked at the stars for a while',
    'read under my blanket with a tiny light',
    'tried to sleep but kept thinking of songs',
  ];
}

/// One thing she did while he was away (or null if he wasn't gone long).
String? whatIDid(Duration away, DateTime now, {Random? rng}) {
  if (away < const Duration(hours: 2)) return null;
  // Something from the middle of the time he was gone.
  final mid = now.subtract(away ~/ 2);
  final list = dayThings(mid.hour);
  return list[(rng ?? Random()).nextInt(list.length)];
}
