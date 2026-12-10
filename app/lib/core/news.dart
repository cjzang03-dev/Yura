// Free news, no key: headlines from news sites' public RSS feeds.
// Her brain (Groq or Gemini) turns them into a short spoken brief, so news
// doesn't use up Google Search.
import 'dart:async';
import 'package:http/http.dart' as http;

const newsFeeds = {
  'Bhutan': ['https://kuenselonline.com/feed/', 'https://news.google.com/rss/search?q=Bhutan&hl=en-IN&gl=IN&ceid=IN:en'],
  'World': ['https://feeds.bbci.co.uk/news/world/rss.xml'],
  'Tech': ['https://feeds.bbci.co.uk/news/technology/rss.xml'],
};

Map<String, List<String>> _cache = {};
DateTime _cacheAt = DateTime(2000);

/// Titles from an RSS feed (newest first).
List<String> rssTitles(String xml, {int max = 5}) {
  String clean(String s) => s
      .replaceAll(RegExp(r'<!\[CDATA\[|\]\]>'), '')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll(RegExp(r'&#0?39;|&#8217;|&rsquo;'), "'")
      .replaceAll(RegExp(r'&#8216;|&lsquo;'), "'")
      .replaceAll(RegExp(r'&#822[01];|&[lr]dquo;'), '"')
      .replaceAll(RegExp(r'&#8211;|&#8212;|&[mn]dash;'), '–')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final out = <String>[];
  for (final item in RegExp(r'<item\b[\s\S]*?</item>').allMatches(xml)) {
    final t = RegExp(r'<title\b[^>]*>([\s\S]*?)</title>').firstMatch(item.group(0)!)?.group(1);
    if (t == null) continue;
    final title = clean(t);
    if (title.isNotEmpty && !out.contains(title)) out.add(title);
    if (out.length >= max) break;
  }
  return out;
}

/// Today's headlines by topic (cached for 30 minutes). Empty when offline.
Future<Map<String, List<String>>> headlines({http.Client? client}) async {
  if (_cache.isNotEmpty && DateTime.now().difference(_cacheAt).inMinutes < 30) return _cache;
  final c = client ?? http.Client();
  final out = <String, List<String>>{};
  await Future.wait(newsFeeds.entries.map((e) async {
    for (final url in e.value) {
      try {
        final res = await c.get(Uri.parse(url), headers: {'user-agent': 'Mozilla/5.0 (Linux; Android) Yura'}).timeout(const Duration(seconds: 8));
        if (res.statusCode != 200) continue;
        final t = rssTitles(res.body);
        if (t.isNotEmpty) {
          out[e.key] = t;
          return;
        }
      } catch (_) {}
    }
  }));
  if (client == null) c.close();
  if (out.isNotEmpty) {
    _cache = out;
    _cacheAt = DateTime.now();
  }
  return out;
}

/// The headlines as a block for her brain.
String headlinesText(Map<String, List<String>> h) => h.isEmpty
    ? ''
    : 'TODAY\'S HEADLINES (from news feeds, just now):\n${h.entries.map((e) => '${e.key}:\n${e.value.map((t) => '- $t').join('\n')}').join('\n')}';
