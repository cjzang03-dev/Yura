import 'song_player.dart' show Song;
// Talks to Yura's native helpers (Android): which app is open, and
// "Watch with me" screen looks. Everything here is off until Hiro allows it.
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'launcher.dart' show isAndroid;
import 'messages.dart';

class Device {
  static const _ch = MethodChannel('yura/device');

  Future<T?> _call<T>(String m, [Map<String, Object?>? args]) async {
    if (!isAndroid) return null;
    try {
      return await _ch.invokeMethod<T>(m, args);
    } catch (_) {
      return null;
    }
  }

  Future<bool> hasUsageAccess() async => await _call<bool>('hasUsageAccess') ?? false;
  Future<void> openUsageAccess() => _call('openUsageAccess');

  /// Opens the phone's own settings page for one of Yura's permissions:
  /// overlay, usage, touch, notifications, battery, or app (location, microphone, camera).
  Future<void> openPermission(String kind) => _call('openPermission', {'kind': kind});
  Future<String?> foregroundApp() => _call<String>('foregroundApp');
  Future<String?> homeApp() => _call<String>('homeApp');

  /// Asks Android to share the screen (Android shows its own question).
  Future<bool> startWatching() async => await _call<bool>('startCapture') ?? false;
  Future<void> stopWatching() => _call('stopCapture');
  Future<bool> watching() async => await _call<bool>('capturing') ?? false;
  Future<Uint8List?> look() => _call<Uint8List>('grab', {'width': 540});

  /// Battery percentage and whether it's charging (null off Android).
  Future<({int level, bool charging})?> battery() async {
    final m = await _call<Map>('battery');
    if (m == null) return null;
    return (level: (m['level'] as num?)?.toInt() ?? -1, charging: m['charging'] == true);
  }

  Future<bool> torch(bool on) async => await _call<bool>('torch', {'on': on}) ?? false;
  Future<void> volume(String action) => _call('volume', {'action': action});
  Future<bool> musicPlaying() async => await _call<bool>('musicPlaying') ?? false;

  /// Asks a music app to find and play something. Returns which app ('' if none could).
  Future<String> playMusic(String query, {String pkg = ''}) async => await _call<String>('playMusic', {'query': query, 'pkg': pkg}) ?? '';

  /// May Yura see the songs saved on the phone? (asks once when [ask]).
  Future<bool> songsAllowed({bool ask = false}) async {
    if (!isAndroid) return false;
    try {
      if (await Permission.audio.isGranted || await Permission.storage.isGranted) return true;
      if (!ask) return false;
      final r = await [Permission.audio, Permission.storage].request();
      return r.values.any((v) => v.isGranted);
    } catch (_) {
      return false;
    }
  }

  /// Songs saved on the phone that match (title, artist or album). Empty query = all.
  List<Song>? _allSongs;
  DateTime _allSongsAt = DateTime(2000);

  /// All songs (query ''): kept for 10 minutes, so "play …" starts at once.
  Future<List<Song>> findSongs(String query) async {
    if (query.isEmpty && _allSongs != null && _allSongs!.isNotEmpty && DateTime.now().difference(_allSongsAt) < const Duration(minutes: 10)) {
      return _allSongs!;
    }
    final raw = await _call<List<Object?>>('findSongs', {'query': query}) ?? const [];
    final found = [
      for (final m in raw.whereType<Map>()) (id: (m['id'] as num).toInt(), title: '${m['title'] ?? ''}', artist: '${m['artist'] ?? ''}', path: '${m['path'] ?? ''}'),
    ];
    if (query.isEmpty) {
      _allSongs = found;
      _allSongsAt = DateTime.now();
    }
    return found;
  }

  /// Plays one of those songs in the phone's own music player.
  Future<bool> playSong(int id) async => await _call<bool>('playSong', {'id': id}) ?? false;

  /// Silences the phone speech engine's start beep for a moment.
  Future<void> quietBeep([int ms = 900]) => _call('quietBeep', {'ms': ms});

  /// pause, play, next, previous: for whatever music or video is playing.
  Future<void> mediaKey(String kind) => _call('mediaKey', {'kind': kind});

  /// Lowers other apps' sound while Yura listens (reels, music), then gives it back.
  Future<void> duck(bool on) => _call('duck', {'on': on});

  /// "Yura touch helper" (an Accessibility service Hiro turns on once):
  /// lets tiny Yura swipe reels for him. It only makes swipes and taps when
  /// he asks; it never reads the screen.
  Future<bool> touchReady() async => await _call<bool>('touchReady') ?? false;

  /// Wi-Fi / mobile data on or off: done, already, failed, notfound, maybe,
  /// or touch (the touch helper is off, so she can't flip it).
  Future<String> network(String what, bool on) async => await _call<String>('network', {'what': what, 'on': on}) ?? 'failed';

  // ---- calls (only after his "yes") ----
  /// Rings [number] (asks for the phone permission the first time). False:
  /// only the dialer opened, and he taps the green button.
  Future<bool> call(String number) async {
    if (!await Permission.phone.isGranted) await Permission.phone.request();
    return await _call<bool>('call', {'number': number}) ?? false;
  }

  // ---- after a phone restart ----
  /// True once if Android opened Yura because the phone restarted.
  Future<bool> startedAtBoot() async => await _call<bool>('startedAtBoot') ?? false;
  /// Yura goes to the background (she keeps listening; tiny Yura shows).
  Future<void> toBack() => _call('toBack');

  // ---- lock-screen Yura ----
  Future<bool> isLocked() async => await _call<bool>('isLocked') ?? false;
  /// Lights the screen and shows Yura over the lock screen.
  Future<void> showOverLock() => _call('showOverLock');
  /// Stops showing over the lock screen (back to it if the phone is still locked).
  Future<void> leaveLock() => _call('leaveLock');
  /// Android asks for his PIN/fingerprint. True once the phone is unlocked.
  Future<bool> askUnlock() async => await _call<bool>('askUnlock') ?? false;

  // ---- messages (only after Hiro allows Notification access) ----
  Future<bool> messagesReady() async => await _call<bool>('messagesReady') ?? false;
  Future<void> openMessageAccess() => _call('openMessageAccess');
  Future<List<ChatMsg>> messages() async =>
      [for (final m in (await _call<List<Object?>>('messages') ?? const []).whereType<Map>()) chatMsgFrom(m)];
  /// Replies through the message's own notification (the app sends it).
  Future<bool> replyMessage(int id, String text) async => await _call<bool>('replyMessage', {'id': id, 'text': text}) ?? false;
  /// Touch helper: writes into the chat box of the app on screen.
  Future<bool> typeText(String text) async => await _call<bool>('typeText', {'text': text}) ?? false;
  /// What's in that chat box now (null: no box found).
  Future<String?> boxText() => _call<String>('boxText');
  Future<bool> tapSend() async => await _call<bool>('tapSend') ?? false;
  Future<String> screenApp() async => await _call<String>('screenApp') ?? '';

  /* ---------- switching and closing apps ---------- */
  /// Quietly closes an app that's in the background (not Yura).
  Future<bool> closeApp(String pkg) async => await _call<bool>('closeApp', {'pkg': pkg}) ?? false;
  /// Apps he used in the last [hours], most recent first.
  Future<List<String>> recentApps({int hours = 3}) async => List<String>.from(await _call<List>('recentApps', {'hours': hours}) ?? const []);
  /// Apps playing music or videos right now (never closed).
  Future<List<String>> playingApps() async => List<String>.from(await _call<List>('playingApps') ?? const []);
  /// The phone's own buttons: recents, home, back (needs the touch helper).
  Future<bool> globalAction(String kind) async => await _call<bool>('globalAction', {'kind': kind}) ?? false;

  /// New messages as they arrive (while Yura is running).
  void onMessage(void Function(ChatMsg m) f) {
    _onMsg = f;
    _listen();
  }

  /// Phone moments: charging, battery_low, earphones, unlock, screen_off, shake.
  void onMoment(void Function(String kind) f) {
    _onMoment = f;
    _listen();
  }

  void Function(ChatMsg m)? _onMsg;
  void Function(String kind)? _onMoment;
  void _listen() {
    if (!isAndroid) return;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'message' && call.arguments is Map) _onMsg?.call(chatMsgFrom(call.arguments as Map));
      if (call.method == 'moment' && call.arguments is String) _onMoment?.call(call.arguments as String);
      return null;
    });
  }
  Future<void> openTouchSettings() => _call('openTouchSettings');

  /// Presses the button with these words on the screen; what she pressed, or ''.
  Future<String> tapLabel(String label) async => await _call<String>('tapLabel', {'label': label}) ?? '';

  /// Where the button with these words is on the screen (dp), or null.
  Future<({double x, double y})?> labelSpot(String label) async => _spot(await _call<Map>('labelSpot', {'label': label}));

  /// Where the message box is on the screen (dp), or null.
  Future<({double x, double y})?> boxSpot() async => _spot(await _call<Map>('boxSpot'));

  static ({double x, double y})? _spot(Map? m) {
    final x = m?['x'], y = m?['y'];
    return x is num && y is num ? (x: x.toDouble(), y: y.toDouble()) : null;
  }

  /// The words on the screen now ("[button] …", "[box] …", text), top to bottom.
  Future<String> screenText() async => await _call<String>('screenText') ?? '';

  /// The buttons she can see on the screen now.
  Future<List<String>> screenLabels() async => ((await _call<List>('screenLabels')) ?? const []).map((e) => '$e').toList();

  /// next, back, like, pause. Returns false if the touch helper is off.
  Future<bool> gesture(String kind) async => await _call<bool>('gesture', {'kind': kind}) ?? false;
}

/// What kind of app this is, for tiny Yura's manners.
/// private: she looks away (hides); home: no app (she falls!); video; social; other.
String appKind(String? pkg, String? home) {
  if (pkg == null || pkg.isEmpty) return 'other';
  if (pkg == home || RegExp(r'launcher|\.home$|bbklauncher|vivo\.launcher').hasMatch(pkg)) return 'home';
  if (pkg == 'com.hiro.yura') return 'yura';
  if (RegExp(r'whatsapp|telegram|messag|orca|signal|viber|line\.android|wechat|imo|\.mms|dialer|contacts|bank|bnb|\bpay|wallet|upi|mbob|tbank|gmail|\.email|password|authenticator|keepass|vault|\.camera|gallery|photos|settings|packageinstaller|permissioncontroller|bhutan.*ndi|\bndi\b', caseSensitive: false).hasMatch(pkg)) {
    return 'private';
  }
  // Browsers and search: she can sit there, but she never looks at the screen.
  if (RegExp(r'chrome|firefox|opera|browser|edge|brave|duckduckgo|googlequicksearchbox|\.search|sbrowser', caseSensitive: false).hasMatch(pkg)) return 'browser';
  if (RegExp(r'youtube|netflix|crunchyroll|primevideo|hotstar|disney|vlc|mxtech|anime|\.video|player', caseSensitive: false).hasMatch(pkg)) return 'video';
  if (RegExp(r'musically|ugc\.trill|tiktok|instagram|facebook|snapchat|twitter|reddit|pinterest|threads', caseSensitive: false).hasMatch(pkg)) return 'social';
  return 'other';
}
