// Opening apps, websites, messages and calls.
// Phone: any installed app by name, plus links (which open the real apps).
// Laptop: websites, and Windows programs by name.
// Messages are only pre-filled: Hiro taps Send himself.
import 'dart:io' show Platform, Process;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:installed_apps/installed_apps.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';
import 'package:url_launcher/url_launcher.dart';
import 'settings.dart';
import 'util.dart' show appNickname;

const webApps = {
  'youtube': 'https://www.youtube.com',
  'instagram': 'https://www.instagram.com',
  'tiktok': 'https://www.tiktok.com',
  'facebook': 'https://www.facebook.com',
  'whatsapp': 'https://wa.me/',
  'spotify': 'https://open.spotify.com',
  'gmail': 'https://mail.google.com',
  'maps': 'https://www.google.com/maps',
  'google': 'https://www.google.com',
  'calendar': 'https://calendar.google.com',
  'drive': 'https://drive.google.com',
  'news': 'https://news.google.com',
  'translate': 'https://translate.google.com',
  'linkedin': 'https://www.linkedin.com',
  'x': 'https://x.com',
  'netflix': 'https://www.netflix.com',
  'canva': 'https://www.canva.com',
};

bool get isAndroid => !kIsWeb && Platform.isAndroid;
bool get isWindows => !kIsWeb && Platform.isWindows;

class OpenResult {
  final String label;
  final String? url; // a link to open (also shown as a button)
  final String? error;
  final String? needsContact;
  OpenResult({this.label = '', this.url, this.error, this.needsContact});
}

Contact? findContact(List<Contact> contacts, String who) {
  final w = who.trim().toLowerCase();
  if (w.isEmpty) return null;
  for (final c in contacts) {
    if (c.name.toLowerCase() == w) return c;
  }
  for (final c in contacts) {
    final n = c.name.toLowerCase();
    if (n.contains(w) || w.contains(n)) return c;
  }
  return null;
}

String _digits(String s) {
  final d = s.replaceAll(RegExp(r'[^\d+]'), '');
  return d.isEmpty ? '' : d[0] + d.substring(1).replaceAll('+', '');
}

String _q(String s) => Uri.encodeComponent(s.trim());

/// Settings pages Yura can open (Android doesn't let apps flip these by themselves).
const settingsPages = {
  'wifi': 'android.settings.panel.action.WIFI',
  'internet': 'android.settings.panel.action.INTERNET_CONNECTIVITY',
  'bluetooth': 'android.settings.BLUETOOTH_SETTINGS',
  'display': 'android.settings.DISPLAY_SETTINGS',
  'brightness': 'android.settings.DISPLAY_SETTINGS',
  'sound': 'android.settings.SOUND_SETTINGS',
  'battery': 'android.intent.action.POWER_USAGE_SUMMARY',
  'location': 'android.settings.LOCATION_SOURCE_SETTINGS',
  'dnd': 'android.settings.ZEN_MODE_SETTINGS',
  'data': 'android.settings.DATA_USAGE_SETTINGS',
  'hotspot': 'android.settings.TETHER_SETTINGS',
  'storage': 'android.settings.INTERNAL_STORAGE_SETTINGS',
  'settings': 'android.settings.SETTINGS',
};

class Launcher {
  /// Starts an Android action (alarm, timer, settings page…). True if it worked.
  Future<bool> intent(String action, {Map<String, dynamic>? args}) async {
    if (!isAndroid) return false;
    try {
      await AndroidIntent(action: action, arguments: args, flags: const [Flag.FLAG_ACTIVITY_NEW_TASK]).launch();
      return true;
    } catch (_) {
      return false;
    }
  }

  List<AppInfo>? _apps;

  Future<List<AppInfo>> installedApps() async {
    if (!isAndroid) return [];
    try {
      return _apps ??= await InstalledApps.getInstalledApps(excludeSystemApps: false, excludeNonLaunchableApps: true);
    } catch (_) {
      return [];
    }
  }

  /// An app's name from its package ("com.instagram.android" → "Instagram"), if known.
  String? nameOf(String pkg) => _apps?.where((a) => a.packageName == pkg).firstOrNull?.name;

  /// Best match for an app name among installed apps (Android).
  Future<AppInfo?> findApp(String name) async {
    final want = appNickname(name).replaceAll(RegExp(r'\s+'), ''); // "insta" → instagram, "fb" → facebook
    if (want.isEmpty) return null;
    final apps = await installedApps();
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');
    for (final a in apps) {
      if (norm(a.name) == want) return a;
    }
    for (final a in apps) {
      if (norm(a.name).startsWith(want) || norm(a.packageName).contains(want)) return a;
    }
    for (final a in apps) {
      if (norm(a.name).contains(want)) return a;
    }
    return null;
  }

  /// Opens an app by its package name (for "switch back").
  Future<bool> openPackage(String pkg) async {
    if (!isAndroid) return false;
    try {
      return await InstalledApps.startApp(pkg) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// "open app=NAME"
  Future<OpenResult> openApp(String name) async {
    final key = name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
    if (isAndroid) {
      final app = await findApp(name);
      if (app != null) {
        var ok = false;
        try {
          ok = await InstalledApps.startApp(app.packageName) ?? false;
        } catch (_) {}
        if (ok) return OpenResult(label: 'Opened ${app.name}');
        if (!webApps.containsKey(key)) return OpenResult(error: "I found ${app.name}, but Android didn't let me open it");
      }
    }
    if (isWindows && !webApps.containsKey(key)) {
      // Windows can start many programs by name (notepad, calc, chrome, spotify…).
      final safe = name.trim().replaceAll(RegExp(r'[^A-Za-z0-9 ._-]'), '');
      if (safe.isNotEmpty) {
        try {
          final r = await Process.run('cmd', ['/c', 'start', '', safe]);
          if (r.exitCode == 0) return OpenResult(label: 'Opened $safe');
        } catch (_) {/* fall through */}
      }
    }
    final url = webApps[key];
    if (url == null) {
      final seen = isAndroid ? ' (I can see ${(await installedApps()).length} apps on this phone)' : '';
      return OpenResult(error: "I couldn't find an app called \"${name.trim()}\"$seen");
    }
    return OpenResult(label: 'Open ${name.trim()}', url: url);
  }

  OpenResult build(String kind, String value, List<Contact> contacts) {
    final parts = value.split('|').map((s) => s.trim()).toList();
    switch (kind) {
      case 'url':
        final s = value.trim();
        if (!RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(s)) return OpenResult(error: "That doesn't look like a web address");
        return OpenResult(label: 'Open ${s.replaceFirst(RegExp(r'^https?://'), '')}', url: s);
      case 'youtube':
        return OpenResult(label: '▶ YouTube: ${value.trim()}', url: 'https://www.youtube.com/results?search_query=${_q(value)}');
      case 'search':
        return OpenResult(label: '🔎 Search: ${value.trim()}', url: 'https://www.google.com/search?q=${_q(value)}');
      case 'maps':
        return OpenResult(label: '📍 Maps: ${value.trim()}', url: 'https://www.google.com/maps/search/?api=1&query=${_q(value)}');
      case 'spotify':
        return OpenResult(label: '🎵 Spotify: ${value.trim()}', url: 'https://open.spotify.com/search/${_q(value)}');
      case 'whatsapp':
        final c = findContact(contacts, parts[0]);
        final text = parts.skip(1).join(' | ');
        var num = _digits(c?.phone ?? (RegExp(r'\d{6,}').hasMatch(parts[0]) ? parts[0] : ''));
        num = num.replaceFirst('+', '');
        return OpenResult(
          label: '💬 WhatsApp${c != null ? ' ${c.name}' : ''}: “${text.length > 40 ? text.substring(0, 40) : text}”',
          url: 'https://wa.me/$num${text.isNotEmpty ? '?text=${_q(text)}' : ''}',
          needsContact: num.isEmpty && parts[0].isNotEmpty ? parts[0] : null,
        );
      case 'sms':
        final c = findContact(contacts, parts[0]);
        final num = _digits(c?.phone ?? parts[0]);
        if (num.isEmpty) return OpenResult(error: "I don't have ${parts[0]}'s number yet");
        final text = parts.skip(1).join(' | ');
        return OpenResult(label: '✉️ SMS ${c?.name ?? num}', url: 'sms:$num${text.isNotEmpty ? '?body=${_q(text)}' : ''}');
      case 'call':
        final c = findContact(contacts, value);
        final num = _digits(c?.phone ?? value);
        if (num.isEmpty) return OpenResult(error: "I don't have ${value.trim()}'s number yet");
        return OpenResult(label: '📞 Call ${c?.name ?? num}', url: 'tel:$num');
      case 'email':
        final c = findContact(contacts, parts.isNotEmpty ? parts[0] : '');
        final to = c?.email.isNotEmpty == true ? c!.email : (parts.isNotEmpty && parts[0].contains('@') ? parts[0] : '');
        final subject = parts.length > 1 ? parts[1] : '';
        final body = parts.length > 2 ? parts.skip(2).join(' | ') : '';
        return OpenResult(label: '📧 Email${c != null ? ' ${c.name}' : ''}: $subject', url: 'mailto:$to?subject=${_q(subject)}&body=${_q(body)}');
    }
    return OpenResult(error: 'Unknown');
  }

  Future<bool> openUrl(String url) async {
    try {
      return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
