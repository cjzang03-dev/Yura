import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yura/core/youtube.dart';

void main() {
  test('she finds the song itself on YouTube (first real video)', () async {
    const page = '{"adSlotRenderer":{"videoId":"AAAAAAAAAAA"}} ... {"videoRenderer":{"videoId":"a2GujJZfXpg","title":"Sparkle"}}';
    expect(firstVideoId(page), 'a2GujJZfXpg');
    final c = MockClient((r) async {
      expect(r.url.queryParameters['search_query'], 'Sparkle RADWIMPS');
      return http.Response(page, 200);
    });
    expect(await youtubeFirst('Sparkle RADWIMPS', client: c), 'https://www.youtube.com/watch?v=a2GujJZfXpg');
    expect(await youtubeFirst('x', client: MockClient((_) async => http.Response('', 500))), isNull);
  });
  test('a clear search for the song he asked for', () {
    expect(songSearch('the music phool'), 'phool song');
    expect(songSearch('Sparkle RADWIMPS'), 'Sparkle RADWIMPS song');
    expect(songSearch('lofi mix'), 'lofi mix');
  });
}
