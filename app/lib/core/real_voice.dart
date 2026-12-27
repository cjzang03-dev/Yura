// Yura's "Real voice": Google's natural Gemini voice (same free key, small
// daily limit). Returns a WAV file to play, or null so she uses the phone voice.
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'brain.dart';
import 'settings.dart';

/// Female Gemini voices (name → what she sounds like).
const realVoices = {
  'Leda': 'Leda · youthful',
  'Aoede': 'Aoede · breezy',
  'Kore': 'Kore · firm, confident',
  'Zephyr': 'Zephyr · bright',
  'Despina': 'Despina · smooth',
  'Sulafat': 'Sulafat · warm',
  'Achernar': 'Achernar · soft',
  'Laomedeia': 'Laomedeia · upbeat',
  'Callirrhoe': 'Callirrhoe · easy-going',
  'Vindemiatrix': 'Vindemiatrix · gentle',
};

// Gemini's voice reads everything in the text, so the mood never goes there.
const _moodStyle = {
  'neutral': 'warm and friendly',
  'happy': 'happy, smiling',
  'laugh': 'amused, with a little laugh',
  'tease': 'playful and teasing',
  'gentle': 'soft and gentle',
  'serious': 'calm and serious',
  'thinking': 'thoughtful',
  'sleepy': 'sleepy and soft',
  'sing': 'singing',
};

/// Builds the request (kept separate so it can be tested).
/// The mood goes in a separate instruction (never read aloud); only her
/// words go in the text. withStyle=false sends just the words.
Map<String, dynamic> speechBody(String text, String voiceName, String mood, {bool withStyle = true}) => <String, dynamic>{
      if (withStyle)
        'systemInstruction': {
          'parts': [
            {
              'text': mood == 'sing'
                  ? 'You are the singing voice of Yura, a young American woman. SING the user text as a song: a sweet, clear melody with rhythm, like a gentle anime song, holding the long notes. Sing every word exactly as written, nothing else.'
                  : 'You are a voice actor for Yura, a young American woman. Read the user text aloud exactly as written, word for word, and nothing else. Tone: ${_moodStyle[mood] ?? _moodStyle['neutral']}.'
            }
          ]
        },
      'contents': [
        {
          'parts': [
            {'text': text}
          ]
        }
      ],
      'generationConfig': <String, dynamic>{
        'responseModalities': ['AUDIO'],
        'speechConfig': <String, dynamic>{
          'voiceConfig': <String, dynamic>{
            'prebuiltVoiceConfig': <String, dynamic>{'voiceName': voiceName}
          }
        },
      },
    };

/// Gemini sends raw 16-bit PCM; players need a WAV header in front.
Uint8List pcmToWav(Uint8List pcm, {int rate = 24000, int channels = 1, int bits = 16}) {
  final h = ByteData(44);
  void str(int at, String v) {
    for (var i = 0; i < v.length; i++) {
      h.setUint8(at + i, v.codeUnitAt(i));
    }
  }

  final byteRate = rate * channels * bits ~/ 8;
  str(0, 'RIFF');
  h.setUint32(4, 36 + pcm.length, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  h.setUint32(16, 16, Endian.little);
  h.setUint16(20, 1, Endian.little);
  h.setUint16(22, channels, Endian.little);
  h.setUint32(24, rate, Endian.little);
  h.setUint32(28, byteRate, Endian.little);
  h.setUint16(32, channels * bits ~/ 8, Endian.little);
  h.setUint16(34, bits, Endian.little);
  str(36, 'data');
  h.setUint32(40, pcm.length, Endian.little);
  return Uint8List.fromList([...h.buffer.asUint8List(), ...pcm]);
}

class RealVoice {
  DateTime? _restUntil; // after the daily limit, rest a while before trying again
  String lastProblem = '';
  bool _style = true; // send her mood as a separate instruction

  bool get resting => _restUntil != null && DateTime.now().isBefore(_restUntil!);
  DateTime? get restUntil => resting ? _restUntil : null;

  /// WAV bytes, or null (no key, limit reached, offline, error) → phone voice.
  Future<Uint8List?> make(Settings s, String text, String mood) async {
    if (s.key.isEmpty || resting || text.trim().isEmpty) return null;
    try {
      if (s.ttsModel.isEmpty) {
        s.ttsModel = pickSpeechModel(await listGeminiModels(s.key, speech: true)) ?? '';
        if (s.ttsModel.isEmpty) {
          lastProblem = 'no voice model for this key';
          _restUntil = DateTime.now().add(const Duration(hours: 6));
          return null;
        }
      }
      Future<http.Response> ask() => http
          .post(
            Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/${Uri.encodeComponent(s.ttsModel)}:generateContent'),
            headers: {'content-type': 'application/json', 'x-goog-api-key': s.key},
            body: jsonEncode(speechBody(text, s.realVoiceName, mood, withStyle: _style)),
          )
          .timeout(const Duration(seconds: 30));
      var res = await ask();
      // If this voice model doesn't take a mood instruction, send just the words from now on.
      if (res.statusCode == 400 && _style) {
        _style = false;
        res = await ask();
      }
      if (res.statusCode != 200) {
        String msg = 'HTTP ${res.statusCode}';
        Duration? wait;
        // Google names the limit: "…PerDay…" is the day's lines, "…PerMinute…" just too fast.
        final daily = utf8.decode(res.bodyBytes, allowMalformed: true).contains('PerDay');
        try {
          final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          msg = '${j['error']?['message'] ?? msg}';
          wait = retryDelayOf(j);
        } catch (_) {}
        lastProblem = msg;
        if (res.statusCode == 429) {
          // Too fast (a few lines a minute): rest just as long as Google says.
          // The day's lines used up: rest until Google's new day (~2 pm Bhutan).
          _restUntil = !daily && wait != null && wait < const Duration(minutes: 10) ? DateTime.now().add(wait + const Duration(seconds: 1)) : nextQuotaReset(DateTime.now());
        } else if (res.statusCode == 404 || msg.toLowerCase().contains('no longer available')) {
          s.ttsModel = ''; // pick another next time
        } else {
          _restUntil = DateTime.now().add(const Duration(minutes: 10));
        }
        return null;
      }
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final parts = (j['candidates'] as List?)?.firstOrNull?['content']?['parts'] as List? ?? const [];
      final data = parts.map((p) => p['inlineData']).where((d) => d != null && d['data'] != null).firstOrNull;
      if (data == null) {
        lastProblem = 'no audio in reply';
        return null;
      }
      final mime = '${data['mimeType'] ?? ''}';
      final rate = int.tryParse(RegExp(r'rate=(\d+)').firstMatch(mime)?.group(1) ?? '') ?? 24000;
      final bytes = base64Decode(data['data']);
      lastProblem = '';
      return mime.contains('wav') ? bytes : pcmToWav(bytes, rate: rate);
    } catch (e) {
      lastProblem = '$e';
      return null; // offline or slow: phone voice
    }
  }
}
