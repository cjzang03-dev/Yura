// "Play <a song>" when it isn't saved on his phone: she finds that song on
// YouTube herself and opens it playing (only the song name is sent).
import 'package:http/http.dart' as http;

/// What to search for a song he asked for: "the music phool" → "phool song".
String songSearch(String q) {
  var x = q.trim().replaceFirst(RegExp(r'^(?:the |a )?(?:music|song|track)(?: (?:called|named))?\s+', caseSensitive: false), '');
  if (x.isEmpty) x = q.trim();
  if (!RegExp(r'\b(song|songs|music|lyrics?|playlist|album|audio|mix|ost|cover)\b', caseSensitive: false).hasMatch(x)) x = '$x song';
  return x;
}

/// The first video on YouTube for [q] (its watch link), or null.
Future<String?> youtubeFirst(String q, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final res = await c
        .get(Uri.parse('https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent(q)}&hl=en'), headers: {'accept-language': 'en'})
        .timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) return null;
    final id = firstVideoId(res.body);
    return id == null ? null : 'https://www.youtube.com/watch?v=$id';
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close();
  }
}

/// The first real video in a YouTube results page (not an ad or a short).
String? firstVideoId(String page) {
  final start = page.indexOf('"videoRenderer"');
  final from = start < 0 ? page : page.substring(start);
  return RegExp(r'"videoId":"([\w-]{11})"').firstMatch(from)?.group(1);
}
