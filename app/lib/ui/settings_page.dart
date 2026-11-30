// Settings: brain, voice, personality, memory, contacts, rules, world, PIN.
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../core/abilities.dart' show glowNames;
import '../core/brain.dart';
import '../core/launcher.dart' show isAndroid;
import '../core/real_voice.dart';
import '../core/settings.dart';
import '../core/world.dart';
import 'pin.dart';
import 'theme.dart';

class SettingsPage extends StatefulWidget {
  final YuraState s;
  const SettingsPage({super.key, required this.s});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  YuraState get s => widget.s;
  Settings get st => s.settings;
  final _city = TextEditingController();
  final _cName = TextEditingController(), _cPhone = TextEditingController();
  final _rule = TextEditingController();
  final _pin = TextEditingController();
  final _geminiKey = TextEditingController(), _claudeKey = TextEditingController();
  String _cityMsg = '', _keyMsg = '', _pinMsg = '', _wakeMsg = '';
  final _picoKey = TextEditingController();

  @override
  void initState() {
    super.initState();
    _city.text = st.city;
    s.loadVoices();
    if (st.key.isNotEmpty) {
      listGeminiModels(st.key).then((m) {
        if (mounted) setState(() => _models = m);
      });
    }
  }

  List<String> _models = [];

  Future<void> _save() async {
    await s.saveSettings();
    setState(() {});
  }

  /// A folded card: title + a one-line summary; tap to open its options.
  Widget _section(String title, List<Widget> children, {String summary = ''}) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Material(
          color: YuraColors.glass2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: YuraColors.line)),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: ValueKey(title),
              tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              iconColor: s.glow,
              collapsedIconColor: YuraColors.muted,
              title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              subtitle: summary.isEmpty ? null : Text(summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: YuraColors.muted, fontSize: 12.5)),
              children: children,
            ),
          ),
        ),
      );

  Widget _sub(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 4),
        child: Text(t, style: TextStyle(color: s.glow, fontSize: 14, fontWeight: FontWeight.w700)),
      );

  Widget _note(String t) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t, style: const TextStyle(color: YuraColors.muted, fontSize: 13)));

  Widget _dropdown<T>(String label, T value, Map<T, String> items, ValueChanged<T?> onChanged) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: DropdownButtonFormField<T>(
          initialValue: items.containsKey(value) ? value : null,
          isExpanded: true,
          decoration: inputStyle(label, s.glow).copyWith(labelText: label),
          items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
          onChanged: onChanged,
        ),
      );

  Widget _item(String text, String action, VoidCallback onTap) => Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.only(left: 12),
        decoration: BoxDecoration(color: YuraColors.field, borderRadius: BorderRadius.circular(10), border: Border.all(color: YuraColors.line)),
        child: Row(children: [Expanded(child: Text(text)), TextButton(onPressed: onTap, child: Text(action))]),
      );

  String _masked(String k) => k.isEmpty ? 'not set' : '${k.substring(0, k.length > 6 ? 6 : k.length)}••••••';

  Future<void> _setKey(String which, String key) async {
    key = key.trim();
    if (which == 'gemini') {
      if (key.isNotEmpty) setState(() => _keyMsg = 'Checking your key with Google…');
      if (key.isNotEmpty && !await checkGeminiKey(key)) {
        setState(() => _keyMsg = "That Gemini key didn't work. Copy it again (no spaces).");
        return;
      }
      st.key = key;
    } else {
      st.claudeKey = key;
    }
    resetBrainMemory();
    await s.saveKeys();
    _geminiKey.clear();
    _keyMsg = key.isEmpty ? 'Key removed.' : 'Key saved ✓ (it stays hidden for safety; the start of it shows above)';
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final glow = s.glow;
    final voices = {for (final v in s.voiceList) v['name']!: '${v['name']} (${v['locale']})'};
    return Scaffold(
      appBar: AppBar(title: const Text('Settings'), backgroundColor: YuraColors.bg),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 40), children: [
        _section('🧠 Brain & security', [
          _dropdown('Which brain', st.brain, const {'gemini': 'Gemini (free)', 'claude': 'Claude (paid, smarter)'}, (v) {
            st.brain = v ?? 'gemini';
            _save();
          }),
          _note('Gemini key: ${_masked(st.key)}'),
          Row(children: [
            Expanded(child: TextField(controller: _geminiKey, obscureText: true, decoration: inputStyle('Paste a new Gemini key', glow))),
            const SizedBox(width: 6),
            IconButton(tooltip: 'Paste', icon: const Icon(Icons.content_paste_rounded), onPressed: () async {
              _geminiKey.text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
            }),
            OutlinedButton(onPressed: () => _setKey('gemini', _geminiKey.text), child: const Text('Save')),
          ]),
          Wrap(spacing: 4, children: [
            TextButton(onPressed: () => s.launcher.openUrl('https://aistudio.google.com/apikey'), child: const Text('Get a free Gemini key ↗')),
            TextButton(
                onPressed: st.key.isEmpty
                    ? null
                    : () async {
                        setState(() => _keyMsg = 'Testing my brain…');
                        final err = await testGemini(st);
                        await s.saveSettings();
                        setState(() => _keyMsg = err == null ? 'Brain test passed ✓ Gemini (${st.model}) is answering.' : 'Brain test failed. Screenshot this for your builder:\n$err');
                      },
                child: const Text('Test my brain')),
          ]),
          if (_keyMsg.isNotEmpty) _note(_keyMsg),
          _dropdown('Gemini model', st.model, {
            st.model: st.model,
            for (final m in _models) m: m.contains('pro') ? '$m (smarter, small free limit)' : m.contains('lite') ? '$m (fastest)' : m,
          }, (v) {
            st.model = v ?? st.model;
            _save();
          }),
          ExpansionTile(
            title: const Text('Claude brain (paid, for later)'),
            tilePadding: EdgeInsets.zero,
            children: [
              _note('Claude key: ${_masked(st.claudeKey)}. From console.anthropic.com; pay per message from prepaid credits.'),
              Row(children: [
                Expanded(child: TextField(controller: _claudeKey, obscureText: true, decoration: inputStyle('sk-ant-…', glow))),
                const SizedBox(width: 6),
                OutlinedButton(onPressed: () => _setKey('claude', _claudeKey.text), child: const Text('Save')),
              ]),
              _dropdown('Claude model', st.claudeModel, claudeModels, (v) {
                st.claudeModel = v ?? st.claudeModel;
                _save();
              }),
              _dropdown('Thinking effort', st.effort, const {'low': 'Low (fast, cheapest)', 'medium': 'Medium', 'high': 'High (deep, slower)'}, (v) {
                st.effort = v ?? 'low';
                _save();
              }),
              _note('If one brain runs out (limit or credits) and the other has a key, Yura switches by herself.'),
            ],
          ),
          _sub('🔐 PIN lock'),
          _note(st.pinHash != null ? 'PIN is on: asked when Yura opens, before Settings and before erasing memories.' : 'No PIN set.'),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _pin,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: inputStyle('New PIN (4–6 digits)', glow).copyWith(counterText: ''),
              ),
            ),
            const SizedBox(width: 6),
            OutlinedButton(
              onPressed: () async {
                if (!RegExp(r'^\d{4,6}$').hasMatch(_pin.text)) {
                  setState(() => _pinMsg = 'The PIN must be 4 to 6 digits.');
                  return;
                }
                if (!await askPin(context, s, 'Enter your current PIN')) return;
                await s.setPin(_pin.text);
                _pin.clear();
                setState(() => _pinMsg = 'PIN saved ✓');
              },
              child: const Text('Set'),
            ),
            const SizedBox(width: 6),
            if (st.pinHash != null)
              OutlinedButton(
                onPressed: () async {
                  if (!await askPin(context, s, 'Enter your PIN to remove it')) return;
                  await s.setPin(null);
                  setState(() => _pinMsg = 'PIN removed.');
                },
                child: const Text('Remove'),
              ),
          ]),
          if (_pinMsg.isNotEmpty) _note(_pinMsg),
        ], summary: '${"${st.brain == 'claude' ? 'Claude' : 'Gemini'} · ${st.model} · key ${st.key.isEmpty ? 'missing' : '✓'}"} · PIN ${st.pinHash != null ? 'on' : 'off'}'),
        _section('🗣️ Voice', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('🎙️ Real voice'),
            subtitle: Text(
                st.realVoice
                    ? 'Google\'s natural voice with feelings (free daily limit, needs internet). When it runs out she uses the phone voice.${s.realVoice.resting ? '\nResting now (limit reached), back later.' : ''}'
                    : 'Off: she uses the phone voice below.',
                style: const TextStyle(color: YuraColors.muted, fontSize: 12.5)),
            value: st.realVoice,
            onChanged: (v) {
              st.realVoice = v;
              _save();
            },
          ),
          if (st.realVoice)
            _dropdown('Real voice', st.realVoiceName, {
              ...realVoices,
              if (!realVoices.containsKey(st.realVoiceName)) st.realVoiceName: st.realVoiceName,
            }, (v) {
              st.realVoiceName = v ?? 'Leda';
              _save();
            }),
          if (st.realVoice && s.realVoice.lastProblem.isNotEmpty) _note('Last real-voice problem: ${s.realVoice.lastProblem}'),
          _dropdown('Phone voice (backup)', st.voice, {'': 'Default voice', ...voices}, (v) {
            st.voice = v ?? '';
            _save();
          }),
          Text('Speed ${st.rate.toStringAsFixed(2)}${st.realVoice ? ' (phone voice)' : ''}'),
          Slider(value: st.rate.clamp(0.7, 1.3), min: 0.7, max: 1.3, divisions: 12, activeColor: glow, onChanged: (v) {
            st.rate = v;
            _save();
          }),
          Text('Pitch ${st.pitch.toStringAsFixed(2)}${st.realVoice ? ' (phone voice)' : ''}'),
          Slider(value: st.pitch.clamp(0.7, 1.5), min: 0.7, max: 1.5, divisions: 16, activeColor: glow, onChanged: (v) {
            st.pitch = v;
            _save();
          }),
          OutlinedButton.icon(
            onPressed: () async {
              await s.say("Hi Hiro! This is how I sound. Not bad, right? Humph, of course not.", mood: 'happy');
              if (mounted) setState(() {});
            },
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Test her voice'),
          ),
          _dropdown('I speak in', st.listen, const {'en-US': 'English (US)', 'en-IN': 'English (India)', 'dz-BT': 'Dzongkha (experimental)', 'hi-IN': 'Hindi'}, (v) {
            st.listen = v ?? 'en-US';
            _save();
          }),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('🎧 Clear hearing'),
            subtitle: const Text(
                'Her Gemini brain listens to your voice itself, with the phone\'s noise remover on. Much better with accents, mixed Dzongkha-English and noisy rooms. Needs internet; offline she uses the phone\'s listening.',
                style: TextStyle(color: YuraColors.muted, fontSize: 12.5)),
            value: st.clearHearing,
            onChanged: (v) {
              st.clearHearing = v;
              _save();
            },
          ),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show captions under Yura'), value: st.captions, onChanged: (v) {
            st.captions = v;
            _save();
          }),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Speak out loud'), value: st.voiceout, onChanged: (v) {
            st.voiceout = v;
            _save();
          }),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Hands-free conversation'),
            subtitle: const Text('After she answers, she listens again by herself. Say “bye” or go quiet to stop.', style: TextStyle(color: YuraColors.muted, fontSize: 12.5)),
            value: st.handsFree,
            onChanged: (v) {
              st.handsFree = v;
              _save();
            },
          ),
        ], summary: "${st.realVoice ? 'Real voice · ${st.realVoiceName}' : 'Phone voice'} · hands-free ${st.handsFree ? 'on' : 'off'}"),
        _section('💜 Personality', [
          _dropdown('Her outfit', st.outfit, const {'auto': 'Kira on special days', 'kira': 'Always kira', 'usual': 'Always usual clothes'}, (v) {
            st.outfit = v ?? 'auto';
            _save();
          }),
          _dropdown('Her look', st.look, const {'full': 'Full body (stands, sits, walks)', 'classic': 'Classic (rooms, weather, blinking face)'}, (v) {
            st.look = v ?? 'full';
            _save();
          }),
          _dropdown('Roast level', st.roast, const {'mild': '🌶️ Mild', 'medium': '🌶️🌶️ Medium', 'nomercy': '🌶️🌶️🌶️ No mercy'}, (v) {
            st.roast = v ?? 'medium';
            _save();
          }),
          _dropdown('Her colour (normal mode)', st.glow, {for (final g in glowNames) g: g[0].toUpperCase() + g.substring(1)}, (v) {
            st.glow = v ?? 'purple';
            _save();
          }),
          _sub('📝 Your rules for Yura'),
          _note('She always follows these. You can also just tell her, e.g. “stop using emojis”.'),
          for (final (i, r) in st.rules.indexed)
            _item('${i + 1}. $r', 'Delete', () {
              st.rules.removeAt(i);
              _save();
            }),
          Row(children: [
            Expanded(child: TextField(controller: _rule, decoration: inputStyle('Add a rule, e.g. Call me Chief', glow))),
            const SizedBox(width: 6),
            OutlinedButton(
              onPressed: () {
                if (_rule.text.trim().isEmpty) return;
                st.rules.add(_rule.text.trim());
                _rule.clear();
                _save();
              },
              child: const Text('Add'),
            ),
          ]),
          _sub('⭐ Her wishlist'),
          _note("Things you asked for that she can't do yet. Send this list to get them built."),
          if (st.wishlist.isEmpty) _note('Empty.'),
          for (final (i, w) in st.wishlist.indexed)
            _item('${i + 1}. $w', 'Delete', () {
              st.wishlist.removeAt(i);
              _save();
            }),
          if (st.wishlist.isNotEmpty)
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: [for (final (i, w) in st.wishlist.indexed) '${i + 1}. $w'].join('\n')));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wishlist copied')));
              },
              child: const Text('Copy list'),
            ),
        ], summary: '${'Roast ${st.roast == 'nomercy' ? 'no mercy' : st.roast} · ${st.glow} glow'} · ${st.rules.length} rules · ${st.wishlist.length} wishes'),
        _section('📚 What she knows', [
          _note('She saves lasting things you tell her. You can also say “forget that”.'),
          if (s.life.memories.isEmpty) _note('Nothing yet. Tell Yura about yourself!'),
          for (final (i, m) in s.life.memories.indexed)
            _item('${i + 1}. ${m.text}', 'Forget', () async {
              await s.life.forgetMemory(i + 1);
              setState(() {});
            }),
          if (s.life.memories.isNotEmpty)
            TextButton(
              onPressed: () async {
                if (!await askPin(context, s, 'PIN to erase all memories')) return;
                await s.life.forgetAll();
                setState(() {});
              },
              child: const Text('Forget everything'),
            ),
          _sub('📇 Contacts'),
          _note('For “message Karma on WhatsApp” or “call Mom”. Include the country code, e.g. +975…'),
          for (final c in st.contacts)
            _item('${c.name}  ${c.phone}', 'Delete', () {
              st.contacts.remove(c);
              _save();
            }),
          Row(children: [
            Expanded(child: TextField(controller: _cName, decoration: inputStyle('Name', glow))),
            const SizedBox(width: 6),
            Expanded(child: TextField(controller: _cPhone, keyboardType: TextInputType.phone, decoration: inputStyle('+975 17…', glow))),
            const SizedBox(width: 6),
            OutlinedButton(
              onPressed: () {
                if (_cName.text.trim().isEmpty || _cPhone.text.trim().isEmpty) return;
                st.contacts.add(Contact(name: _cName.text.trim(), phone: _cPhone.text.trim()));
                _cName.clear();
                _cPhone.clear();
                _save();
              },
              child: const Text('Add'),
            ),
          ]),
        ], summary: '${s.life.memories.length} memories · ${st.contacts.length} contacts'),
        _section('🌍 World & reminders', [
          Row(children: [
            Expanded(child: TextField(controller: _city, decoration: inputStyle(st.followLocation ? 'City (used when location is off)' : 'City for weather (Thimphu)', glow))),
            const SizedBox(width: 6),
            OutlinedButton(
              onPressed: () async {
                final name = _city.text.trim();
                if (name.isEmpty) {
                  st
                    ..city = ''
                    ..lat = null
                    ..lon = null;
                } else {
                  final loc = await Weather.findCity(name).catchError((_) => null);
                  if (loc == null) {
                    setState(() => _cityMsg = 'City not found, try again.');
                    return;
                  }
                  st
                    ..city = loc.city
                    ..lat = loc.lat
                    ..lon = loc.lon;
                  _city.text = loc.city;
                }
                _cityMsg = 'Saved ✓';
                await _save();
                await s.refreshWeather();
              },
              child: const Text('Save'),
            ),
          ]),
          if (_cityMsg.isNotEmpty) _note(_cityMsg),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Follow my location'),
            subtitle: Text(
              s.here.place.isNotEmpty
                  ? 'Yura knows you\'re in ${s.here.place}. Your exact position stays on the phone; she only gets the town name.'
                  : 'Use the phone\'s GPS (works offline) for weather and “near me”. Your exact position stays on the phone.',
              style: const TextStyle(color: YuraColors.muted, fontSize: 12.5),
            ),
            value: st.followLocation,
            onChanged: (v) async {
              st.followLocation = v;
              await _save();
              if (v) await s.updateLocation();
              await s.refreshWeather();
              setState(() {});
            },
          ),
          _dropdown('Weather effects', st.fx, const {'on': 'On', 'light': 'Light (for slow devices)', 'off': 'Off'}, (v) {
            st.fx = v ?? 'on';
            _save();
          }),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('She moves between her places on her own'), value: st.routine, onChanged: (v) {
            st.routine = v;
            _save();
          }),
          ExpansionTile(
            title: const Text('Test weather, season and time'),
            tilePadding: EdgeInsets.zero,
            children: [
              _dropdown('Weather', s.testWeather, const {'': 'Live', 'clear': 'clear', 'cloudy': 'cloudy', 'rain': 'rain', 'storm': 'storm', 'snow': 'snow', 'fog': 'fog'}, (v) {
                s.testWeather = v ?? '';
                _save();
              }),
              _dropdown('Season', s.testSeason, const {'': 'Live', 'spring': 'spring', 'summer': 'summer', 'autumn': 'autumn', 'winter': 'winter'}, (v) {
                s.testSeason = v ?? '';
                _save();
              }),
              _dropdown('Time', s.testTime, const {'': 'Live', 'day': 'day', 'night': 'night'}, (v) {
                s.testTime = v ?? '';
                _save();
              }),
            ],
          ),
          _sub('⏰ Reminders & alarms'),
          _note(isAndroid
              ? 'Reminders ring as real phone alarms, even when Yura is closed. Allow notifications and alarms when asked.'
              : 'Reminders show as notifications while Yura is running.'),
          OutlinedButton(onPressed: () => s.alarms.askPermissions(), child: const Text('Allow notifications & alarms')),
        ], summary: "${st.followLocation ? 'Follows your location' : (st.city.isEmpty ? 'Thimphu' : st.city)} · effects ${st.fx}"),
        _section('🧚 Tiny Yura & background', [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tiny Yura over other apps'),
            subtitle: const Text('When you leave the app, a little Yura stays on your screen. Tap her to talk, drag her anywhere, long-press to hide.',
                style: TextStyle(color: YuraColors.muted, fontSize: 12.5)),
            value: st.miniYura,
            onChanged: (v) async {
              if (v && !await s.mini.permitted()) {
                setState(() => _wakeMsg = 'Allow "Display over other apps" for Yura, then come back.');
                final ok = await s.mini.askPermission();
                if (!ok) return;
              }
              st.miniYura = v;
              _wakeMsg = v ? 'Tiny Yura is on ✓ Leave the app to see her.' : '';
              await _save();
            },
          ),
          FutureBuilder<bool>(
            future: s.mini.permitted(),
            builder: (context, snap) {
              final ok = snap.data ?? false;
              return Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(ok ? '✓ Allowed to show over other apps' : '⚠️ Not allowed to show over other apps yet',
                    style: TextStyle(color: ok ? YuraColors.muted : const Color(0xFFFFB86B), fontSize: 13)),
                if (!ok)
                  FilledButton(
                    onPressed: () async {
                      await s.mini.askPermission();
                      setState(() {});
                    },
                    child: const Text('Allow'),
                  ),
                if (ok)
                  OutlinedButton(
                    onPressed: () async {
                      await s.mini.show();
                      setState(() => _wakeMsg = s.mini.lastError.isEmpty ? 'Tiny Yura is out ✓ Press Home to see her over other apps.' : 'Could not show her: ${s.mini.lastError}');
                    },
                    child: const Text('Show her now'),
                  ),
              ]);
            },
          ),
          if (s.mini.lastError.isNotEmpty && _wakeMsg.isEmpty) _note('Last problem: ${s.mini.lastError}'),
          const Divider(color: YuraColors.line),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tiny Yura knows which app you\'re in'),
            subtitle: const Text('She sits on top of apps by herself, falls when you go to the home screen, and hides in private apps (chats, banking, camera, settings). Only the app\'s name is used; nothing leaves your phone.',
                style: TextStyle(color: YuraColors.muted, fontSize: 12.5)),
            value: st.appAware,
            onChanged: (v) async {
              st.appAware = v;
              await _save();
            },
          ),
          if (st.appAware)
            FutureBuilder<bool>(
              future: s.phone.hasUsageAccess(),
              builder: (context, snap) => (snap.data ?? false)
                  ? _note('✓ Usage access allowed')
                  : Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      const Text('⚠️ Needs "Usage access"', style: TextStyle(color: Color(0xFFFFB86B), fontSize: 13)),
                      FilledButton(
                        onPressed: () async {
                          await s.phone.openUsageAccess();
                          setState(() {});
                        },
                        child: const Text('Allow'),
                      ),
                    ]),
            ),
          const Divider(color: YuraColors.line),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('👀 Watch with me'),
            subtitle: const Text(
                'Tiny Yura looks at your screen about every 40 seconds and reacts, only in video and reels apps (YouTube, TikTok, Instagram, Facebook). Never in chats, messages, browsers, searches, banking or other apps. '
                'Android asks you each time and shows a "sharing screen" icon. Pictures go to your Gemini brain only. Netflix-type apps show black to her. Uses your free daily messages.',
                style: TextStyle(color: YuraColors.muted, fontSize: 12.5)),
            value: s.watching,
            onChanged: (v) async {
              if (v) {
                final ok = await s.startWatching();
                setState(() => _wakeMsg = ok ? 'Watching with you ✓ Open your anime or reels!' : 'Android didn\'t allow it. Tap "Start now" when it asks.');
              } else {
                await s.stopWatching();
                setState(() => _wakeMsg = 'Stopped watching.');
              }
            },
          ),
          const Divider(color: YuraColors.line),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Listen for "Hey Yura"'),
            subtitle: Text(
                s.wakeWords.running
                    ? 'Listening ✓ (a small notification shows while she listens)'
                    : 'Works even in other apps. Needs a free Picovoice key and your "Hey Yura" file (steps below).',
                style: const TextStyle(color: YuraColors.muted, fontSize: 12.5)),
            value: st.wakeWord,
            onChanged: (v) async {
              st.wakeWord = v;
              await _save();
              await s.startWakeWord();
              setState(() => _wakeMsg = !v
                  ? 'Stopped listening for "Hey Yura".'
                  : s.wakeWords.running
                      ? 'Listening for "Hey Yura" ✓'
                      : 'Not listening yet: ${s.wakeWords.problem.isNotEmpty ? s.wakeWords.problem : 'add your key and "Hey Yura" file below.'}');
            },
          ),
          _note('Picovoice key: ${_masked(st.picoKey)}'),
          Row(children: [
            Expanded(child: TextField(controller: _picoKey, obscureText: true, decoration: inputStyle('Paste your Picovoice AccessKey', glow))),
            const SizedBox(width: 6),
            IconButton(tooltip: 'Paste', icon: const Icon(Icons.content_paste_rounded), onPressed: () async {
              _picoKey.text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
            }),
            OutlinedButton(
                onPressed: () async {
                  st.picoKey = _picoKey.text.trim();
                  _picoKey.clear();
                  await s.saveKeys();
                  await _save();
                  await s.startWakeWord();
                  setState(() => _wakeMsg = st.picoKey.isEmpty ? 'Key removed.' : 'Key saved ✓');
                },
                child: const Text('Save')),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: Text(st.wakeFile.isEmpty ? 'Choose "Hey Yura" file (.ppn)' : 'Change "Hey Yura" file'),
              onPressed: () async {
                try {
                  final files = await FilePicker.pickFiles(type: FileType.any);
                  if (files.isEmpty) return;
                  final f = files.first;
                  if (!f.name.toLowerCase().endsWith('.ppn')) {
                    setState(() => _wakeMsg = 'That isn\'t a .ppn file. Unzip the download from Picovoice and pick the .ppn inside.');
                    return;
                  }
                  final dir = await getApplicationSupportDirectory();
                  final dest = File('${dir.path}/hey_yura.ppn');
                  await dest.writeAsBytes(await f.readAsBytes());
                  st.wakeFile = dest.path;
                  await _save();
                  await s.startWakeWord();
                  setState(() => _wakeMsg = '"Hey Yura" file saved ✓');
                } catch (e) {
                  setState(() => _wakeMsg = 'Could not read that file: $e');
                }
              },
            ),
            TextButton(onPressed: () => s.launcher.openUrl('https://console.picovoice.ai/'), child: const Text('Picovoice Console ↗')),
          ]),
          if (_wakeMsg.isNotEmpty) _note(_wakeMsg),
          _note('How to get them (free): 1) Sign up at console.picovoice.ai (personal use). 2) Copy your AccessKey. '
              '3) Porcupine → type "Hey Yura" → train → choose Android → download, unzip, and pick the .ppn file here.'),
        ], summary: "${st.miniYura ? 'Tiny Yura on' : 'Tiny Yura off'} · ${st.wakeWord ? (s.wakeWords.running ? '"Hey Yura" listening' : '"Hey Yura" needs setup') : '"Hey Yura" off'}"),
        const SizedBox(height: 20),
        _note('Yura · app v0.5 · your keys, memories and chats stay on this device. Messages go only to the brain you choose.'),
      ]),
    );
  }
}
