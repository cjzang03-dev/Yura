// Yura's settings. Brain keys live in the device's secure vault
// (Android Keystore / Windows Credential Manager); everything else in
// normal app storage on the device.
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Contact {
  String name, phone, email;
  Contact({required this.name, this.phone = '', this.email = ''});
  Map<String, dynamic> toJson() => {'name': name, 'phone': phone, 'email': email};
  factory Contact.fromJson(Map<String, dynamic> j) =>
      Contact(name: j['name'] ?? '', phone: j['phone'] ?? '', email: j['email'] ?? '');
}

class Settings {
  // brain
  String key = '';
  String model = 'gemini-2.5-flash';
  String brain = 'gemini';
  String claudeKey = '';
  String groqKey = ''; // free backup brain, ears and voice (console.groq.com)
  String claudeModel = 'claude-opus-5-5';
  String effort = 'low';
  // voice
  String voice = '';
  double rate = 1.0;
  double pitch = 1.1;
  String listen = 'en-US';
  bool captions = true;
  bool voiceout = true;
  bool handsFree = true; // keep listening after she answers
  bool onlyMyVoice = false; // she answers only Hiro's voice (once she has learned it)
  bool cameraComments = true; // in camera mode she comments by herself (until he says "comments off")
  bool tellMessages = true; // say who messaged
  bool readMessages = true; // and read their words aloud (his phone may not be in his hand)
  bool lockYura = true; // "Hey Yura" with the phone locked: she shows over the lock screen
  bool realVoice = true; // Gemini's natural voice (free daily limit), phone voice as backup
  String realVoiceName = 'Leda';
  String ttsModel = ''; // chosen automatically
  String groqVoice = 'hannah'; // Groq's natural voice (used when Gemini's voice is resting)
  /// Her sounds that Groq's voice makes for real (sound → tag), picked by Hiro in "Test her sounds".
  Map<String, String> groqSounds = {};
  /// Hiro's birthday "MM-DD" (balloons and a wish that day), and room decorations on special days.
  String birthday = '';
  bool festive = true;
  // personality
  String roast = 'medium';
  bool freeTalk = true; // talks like a real person: blunt, opinions, no lectures
  bool swearing = true; // casual swearing when the mood fits
  String glow = 'purple';
  String outfit = 'auto'; // auto: kira on special days · kira · usual
  String theme = 'dark'; // always dark (Hiro's choice)
  bool wordsOnScreen = false; // her words stay in the Chat, not on her
  String musicApp = ''; // '' auto, spotify, ytmusic, youtube
  bool nightWrap = true; // 9:30 pm "how was your day?"
  bool phoneToo = true; // turning something off here also opens the phone's permission page
  bool morningBrief = true; // weather + news when she wakes up (7 am)
  int scrollEvery = 15; // "keep scrolling": seconds per reel
  List<String> rules = [];
  List<String> wishlist = [];
  List<Contact> contacts = [];
  // world
  String fx = 'on';
  String city = '';
  double? lat, lon;
  bool routine = true;
  bool followLocation = true; // use the phone's GPS for weather and "near me"
  // safety
  String? pinHash, pinSalt;
  bool demoSkipped = false;
  // tiny Yura over other apps, and "Hey Yura"
  bool miniYura = true;
  bool clearHearing = true; // Gemini listens to Hiro's voice itself (better with accents and noise)
  bool appAware = true; // tiny Yura knows which app is open (needs Usage access)
  bool watchWithMe = false; // she reacts to what's on screen (asks Android each time)
  bool wakeWord = false;

  bool get hasBrain => key.isNotEmpty || claudeKey.isNotEmpty || groqKey.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'model': model, 'brain': brain, 'claudeModel': claudeModel, 'effort': effort,
        'voice': voice, 'rate': rate, 'pitch': pitch, 'listen': listen, 'captions': captions, 'voiceout': voiceout, 'handsFree': handsFree, 'cameraComments': cameraComments, 'onlyMyVoice': onlyMyVoice, 'tellMessages': tellMessages, 'readMessages': readMessages, 'lockYura': lockYura,
        'realVoice': realVoice, 'realVoiceName': realVoiceName, 'ttsModel': ttsModel, 'groqVoice': groqVoice, 'groqSounds': groqSounds, 'birthday': birthday, 'festive': festive,
        'roast': roast, 'freeTalk': freeTalk, 'swearing': swearing, 'glow': glow, 'outfit': outfit,
        'theme': theme, 'wordsOnScreen': wordsOnScreen, 'phoneToo': phoneToo, 'nightWrap': nightWrap, 'musicApp': musicApp, 'morningBrief': morningBrief, 'scrollEvery': scrollEvery, 'rules': rules, 'wishlist': wishlist,
        'contacts': contacts.map((c) => c.toJson()).toList(),
        'fx': fx, 'city': city, 'lat': lat, 'lon': lon, 'routine': routine, 'followLocation': followLocation,
        'miniYura': miniYura, 'clearHearing': clearHearing, 'appAware': appAware, 'wakeWord': wakeWord,
        'pinHash': pinHash, 'pinSalt': pinSalt, 'demoSkipped': demoSkipped,
      };

  void fromJson(Map<String, dynamic> j) {
    model = j['model'] ?? model;
    brain = j['brain'] ?? brain;
    claudeModel = j['claudeModel'] ?? claudeModel;
    effort = j['effort'] ?? effort;
    voice = j['voice'] ?? voice;
    rate = (j['rate'] as num?)?.toDouble() ?? rate;
    pitch = (j['pitch'] as num?)?.toDouble() ?? pitch;
    listen = j['listen'] ?? listen;
    captions = j['captions'] ?? captions;
    voiceout = j['voiceout'] ?? voiceout;
    handsFree = j['handsFree'] ?? handsFree;
    cameraComments = j['cameraComments'] ?? cameraComments;
    onlyMyVoice = j['onlyMyVoice'] ?? onlyMyVoice;
    tellMessages = j['tellMessages'] ?? tellMessages;
    readMessages = j['readMessages'] ?? readMessages;
    lockYura = j['lockYura'] ?? lockYura;
    realVoice = j['realVoice'] ?? realVoice;
    realVoiceName = j['realVoiceName'] ?? realVoiceName;
    ttsModel = j['ttsModel'] ?? ttsModel;
    groqVoice = j['groqVoice'] ?? groqVoice;
    groqSounds = Map<String, String>.from(j['groqSounds'] ?? groqSounds);
    birthday = j['birthday'] ?? birthday;
    festive = j['festive'] ?? festive;
    roast = j['roast'] ?? roast;
    freeTalk = j['freeTalk'] ?? freeTalk;
    swearing = j['swearing'] ?? swearing;
    // Always purple and always dark now, whatever an old save says.
    wordsOnScreen = j['wordsOnScreen'] ?? wordsOnScreen;
    phoneToo = j['phoneToo'] ?? phoneToo;
    nightWrap = j['nightWrap'] ?? nightWrap;
    musicApp = j['musicApp'] ?? musicApp;
    morningBrief = j['morningBrief'] ?? morningBrief;
    scrollEvery = (j['scrollEvery'] as num?)?.toInt() ?? scrollEvery;
    outfit = j['outfit'] ?? outfit;
    rules = List<String>.from(j['rules'] ?? const []);
    wishlist = List<String>.from(j['wishlist'] ?? const []);
    contacts = ((j['contacts'] as List?) ?? const []).map((c) => Contact.fromJson(Map<String, dynamic>.from(c))).toList();
    fx = j['fx'] ?? fx;
    city = j['city'] ?? city;
    lat = (j['lat'] as num?)?.toDouble();
    lon = (j['lon'] as num?)?.toDouble();
    routine = j['routine'] ?? routine;
    followLocation = j['followLocation'] ?? followLocation;
    miniYura = j['miniYura'] ?? miniYura;
    clearHearing = j['clearHearing'] ?? clearHearing;
    appAware = j['appAware'] ?? appAware;
    wakeWord = j['wakeWord'] ?? wakeWord;
    pinHash = j['pinHash'];
    pinSalt = j['pinSalt'];
    demoSkipped = j['demoSkipped'] ?? demoSkipped;
  }
}

class SettingsStore {
  static const _secure = FlutterSecureStorage();
  static const _prefsKey = 'yura.settings';

  static Future<Settings> load() async {
    final s = Settings();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null) {
      try {
        s.fromJson(jsonDecode(raw));
      } catch (_) {/* start fresh */}
    }
    try {
      s.key = await _secure.read(key: 'gemini_key') ?? '';
      s.claudeKey = await _secure.read(key: 'claude_key') ?? '';
      s.groqKey = await _secure.read(key: 'groq_key') ?? '';
      await _secure.delete(key: 'pico_key'); // Picovoice is gone: forget the old key
    } catch (_) {/* vault unavailable */}
    return s;
  }

  static Future<void> save(Settings s) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(s.toJson()));
  }

  static Future<void> saveKeys(Settings s) async {
    try {
      await _secure.write(key: 'gemini_key', value: s.key);
      await _secure.write(key: 'claude_key', value: s.claudeKey);
      await _secure.write(key: 'groq_key', value: s.groqKey);
    } catch (_) {/* vault unavailable */}
  }
}

/// Simple JSON lists kept on the device: chat, memories, tasks, reminders.
class Store {
  static Future<List<Map<String, dynamic>>> list(String name) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('yura.$name');
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveList(String name, List<Map<String, dynamic>> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('yura.$name', jsonEncode(items));
  }

  static Future<String?> getString(String name) async => (await SharedPreferences.getInstance()).getString('yura.$name');
  static Future<void> setString(String name, String value) async =>
      (await SharedPreferences.getInstance()).setString('yura.$name', value);
}
