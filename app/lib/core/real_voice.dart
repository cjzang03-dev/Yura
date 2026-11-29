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

const _moodStyle = {
  'neutral': 'in a warm, natural, friendly way',
  'happy': 'happily, with a smile in your voice',
  'laugh': 'laughing a little, amused and playful',
  'tease': 'teasing playfully, a little smug',
  'gentle': 'softly and gently, caring',
  'serious': 'calmly and seriously',
  'thinking': 'thoughtfully, a little slower',
  'sleepy': 'sleepily, slow and soft',
};

/// Builds the request (kept separate so it can be tested).
Map<String, dynamic> speechBody(String text, String voiceName, String mood) => <String, dynamic>{
      'contents': [
        {
          'parts': [
            {'text': 'You are Yura, a young American woman in her twenties. Read this aloud ${_moodStyle[mood] ?? _moodStyle['neutral']}, like a real person talking to a close friend:\n$text'}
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

  bool get resting => _restUntil != null && DateTime.now().isBefore(_restUntil!);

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
      final res = await http
          .post(
            Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/${Uri.encodeComponent(s.ttsModel)}:generateContent'),
            headers: {'content-type': 'application/json', 'x-goog-api-key': s.key},
            body: jsonEncode(speechBody(text, s.realVoiceName, mood)),
          )
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) {
        String msg = 'HTTP ${res.statusCode}';
        try {
          msg = '${jsonDecode(utf8.decode(res.bodyBytes))['error']?['message'] ?? msg}';
        } catch (_) {}
        lastProblem = msg;
        if (res.statusCode == 429) {
          _restUntil = DateTime.now().add(const Duration(hours: 1));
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
