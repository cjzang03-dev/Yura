// Settings: brain, voice, personality, memory, contacts, rules, world, PIN.

import 'dart:io' show exit;
import 'dart:math' show min;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';

import '../app_state.dart';
import '../core/backup.dart';
import '../core/brain.dart';
import '../core/launcher.dart' show isAndroid;
import '../core/real_voice.dart';
import '../core/settings.dart';
import '../core/voice_match.dart' show VoiceVerdict;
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
  final _geminiKey = TextEditingController(), _groqKey = TextEditingController();
  String _cityMsg = '', _keyMsg = '', _pinMsg = '', _wakeMsg = '', _backupMsg = '';

  @override
  void initState() {
    super.initState();
    _city.text = st.city;
  }

  static String _niceBirthday(String md) {
    const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    final p = md.split('-');
    return '${int.parse(p[1])} ${months[int.parse(p[0]) - 1]}';
  }

  /// "Learn my voice": he reads 8 short lines; she makes his voiceprint.
  Future<void> _learnVoice() async {
    const lines = [
      'Yura, it\'s me, Hiro. Good morning!',
      'Hey Yura, open YouTube and play some anime.',
      'Kuzuzangpo la. How is the weather in Thimphu today?',
      'Yura, remind me to call my mom at six.',
      'Thanks Yura, you\'re the best assistant in Bhutan.',
      'Yura, what\'s on my list for today? Read it to me slowly.',
      'Turn on the torch, Yura, it\'s getting dark outside.',
      'Yura, play the next song and turn the volume up a little.',
    ];
    final clips = <Uint8List>[];
    var status = 'Somewhere quiet, phone in your hand like normal. Tap Start, then just read each line: she moves on by herself.';
    var recording = false, started = false, closed = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      isDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final i = clips.length;
        // Hands-free: after Start she listens line after line by herself.
        Future<void> record() async {
          if (closed) return;
          set(() {
            started = true;
            recording = true;
            status = '🎤 Listening… read the line.';
          });
          final wav = await s.recordForVoice();
          if (closed) return;
          if (wav == null || wav.length < 44 + 16000 * 2) {
            set(() => status = "Too short or too quiet: read the whole line again.");
            await Future.delayed(const Duration(milliseconds: 900));
            return record();
          }
          clips.add(wav);
          if (clips.length < lines.length) {
            set(() => status = 'Got it ✓ Next line…');
            await Future.delayed(const Duration(milliseconds: 700));
            return record();
          }
          set(() => status = 'Learning your voice…');
          final err = await s.learnVoice(clips);
          if (err != null) {
            clips.clear();
            set(() {
              recording = false;
              started = false;
              status = err;
            });
            return;
          }
          if (ctx.mounted) Navigator.of(ctx).pop();
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✓ She knows your voice now')));
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Learn my voice  ${min(i + 1, lines.length)} / ${lines.length}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 14),
              Text('“${lines[min(i, lines.length - 1)]}”', style: const TextStyle(fontSize: 20, height: 1.35)),
              const SizedBox(height: 14),
              Text(status, style: TextStyle(color: YuraColors.muted)),
              const SizedBox(height: 16),
              Row(children: [
                FilledButton.icon(
                  onPressed: recording || started ? null : record,
                  icon: const Icon(Icons.mic_rounded),
                  label: Text(recording || started ? 'Listening…' : (clips.isEmpty ? 'Start' : 'Try again')),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () {
                    closed = true;
                    if (recording) s.ear.finish();
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Cancel'),
                ),
              ]),
            ]),
          ),
        );
      }),
    );
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    await s.saveSettings();
    setState(() {});
  }

  /// A folded card: title + a one-line summary; tap to open its options.
  Widget _section(String title, List<Widget> children, {String summary = ''}) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Material(
      color: YuraColors.glass2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: YuraColors.line),
      ),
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
          subtitle: summary.isEmpty
              ? null
              : Text(
                  summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: YuraColors.muted, fontSize: 12.5),
                ),
          children: children,
        ),
      ),
    ),
  );

  Widget _sub(String t) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 4),
    child: Text(
      t,
      style: TextStyle(color: s.glow, fontSize: 14, fontWeight: FontWeight.w700),
    ),
  );

  Widget _note(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(t, style: TextStyle(color: YuraColors.muted, fontSize: 13)),
  );

  Widget _dropdown<T>(String label, T value, Map<T, String> items, ValueChanged<T?> onChanged) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: DropdownButtonFormField<T>(
      initialValue: items.containsKey(value) ? value : null,
      isExpanded: true,
      decoration: inputStyle(label, s.glow).copyWith(labelText: label),
      items: [
        for (final e in items.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    ),
  );

  Widget _item(String text, String action, VoidCallback onTap) => Container(
    margin: const EdgeInsets.symmetric(vertical: 3),
    padding: const EdgeInsets.only(left: 12),
    decoration: BoxDecoration(
      color: YuraColors.field,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: YuraColors.line),
    ),
    child: Row(
      children: [
        Expanded(child: Text(text)),
        TextButton(onPressed: onTap, child: Text(action)),
      ],
    ),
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
    } else if (which == 'groq') {
      if (key.isNotEmpty) setState(() => _keyMsg = 'Checking your key with Groq…');
      if (key.isNotEmpty && !await checkGroqKey(key)) {
        setState(() => _keyMsg = "That Groq key didn't work. Copy it again (it starts with gsk_).");
        return;
      }
      st.groqKey = key;
    } else {
      st.claudeKey = key;
    }
    resetBrainMemory();
    await s.saveKeys();
    _geminiKey.clear();
    _groqKey.clear();
    _keyMsg = key.isEmpty ? 'Key removed.' : 'Key saved ✓ (it stays hidden for safety; the start of it shows above)';
    await _save();
  }

  /// Turned something off: also take Hiro to the phone's page to turn the permission off there.
  Future<void> _phoneOff(String kind, String what) async {
    if (!isAndroid || !s.settings.phoneToo) return;
    setState(() => _wakeMsg = 'Opening phone settings: turn off $what there too.');
    await s.phone.openPermission(kind);
  }

  Widget _switch(String title, bool value, ValueChanged<bool> onChanged, {String? sub}) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: sub == null ? null : Text(sub, style: TextStyle(color: YuraColors.muted, fontSize: 12.5)),
    value: value,
    onChanged: onChanged,
  );

  /// One of the three main cards (always open).
  Widget _card(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Material(
      color: YuraColors.glass2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: YuraColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(color: s.glow, fontSize: 13.5, fontWeight: FontWeight.w700, letterSpacing: 0.3),
            ),
            const SizedBox(height: 4),
            ...children,
          ],
        ),
      ),
    ),
  );

  Widget _status(bool ok, String good, String bad, {String? button, VoidCallback? onTap}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(ok ? '✓ $good' : '⚠️ $bad', style: TextStyle(color: ok ? YuraColors.muted : const Color(0xFFE59A3A), fontSize: 13.5)),
        if (!ok && button != null) FilledButton(onPressed: onTap, child: Text(button)),
      ],
    ),
  );

  bool _advanced = false;

  @override
  Widget build(BuildContext context) {
    final glow = s.glow;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings'), backgroundColor: YuraColors.bg),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 40),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: glow.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
            child: Text(
              '💡 You don\'t need this page much. Just tell her: "speak slower", "turn off Hey Yura", "keep scrolling every 20 seconds"… Keys, PIN and phone permissions stay here.',
              style: TextStyle(fontSize: 13.5, color: YuraColors.text),
            ),
          ),
          // ---------------- 1. Yura ----------------
          _card('💙 YURA', [
            _switch(
              '🎙️ Real voice',
              st.realVoice,
              (v) {
                st.realVoice = v;
                _save();
              },
              sub: st.realVoice
                  ? 'Google\'s natural voice${s.realVoice.resting ? ' (resting now, back later)' : ''}${st.groqKey.isNotEmpty ? ', then Groq\'s natural voice${s.groqVoice.resting ? ' (resting)' : ''}' : ''}. The phone voice is the last backup.'
                  : 'Off: phone voice.',
            ),
            if (st.realVoice)
              _dropdown('Her voice', st.realVoiceName, {...realVoices, if (!realVoices.containsKey(st.realVoiceName)) st.realVoiceName: st.realVoiceName}, (v) {
                st.realVoiceName = v ?? 'Leda';
                _save();
              }),
            if (st.realVoice && st.groqKey.isNotEmpty)
              _dropdown('Her Groq voice', st.groqVoice, groqVoices, (v) {
                st.groqVoice = v ?? 'hannah';
                _save();
              }),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Talking speed ${st.rate.toStringAsFixed(1)}'),
            ),
            Slider(
              value: st.rate.clamp(0.7, 1.3),
              min: 0.7,
              max: 1.3,
              divisions: 12,
              activeColor: glow,
              onChanged: (v) {
                st.rate = v;
                _save();
              },
            ),
            _switch(
              '"Hey Yura"',
              st.wakeWord,
              (v) async {
                st.wakeWord = v;
                await _save();
                await s.startWakeWord();
                if (!v) await _phoneOff('app', 'Permissions → Microphone (if you don\'t want her to hear you at all)');
                setState(
                  () => _wakeMsg = !v
                      ? 'Stopped listening for "Hey Yura".'
                      : s.wakeWords.running
                      ? 'Listening for "Hey Yura" ✓'
                      : 'Not listening yet${s.wakeWords.problem.isNotEmpty ? ': ${s.wakeWords.problem}' : '.'}',
                );
              },
              sub: s.wakeWords.running
                  ? (s.wakeWords.quiet
                      ? 'Listening ✓ quietly with Groq\'s ears (no beeps). A small notification shows while she listens.'
                      : 'Listening ✓ with the phone\'s speech recognition${st.groqKey.isEmpty ? ' (add a Groq key for quiet, better hearing)' : ''}. A small notification shows while she listens.')
                  : 'Just say her name anytime, in other apps too: "Yura", "Good morning Yura", "Thanks Yura", "Yura, open YouTube". No key needed.',
            ),
            if (_wakeMsg.isNotEmpty) _note(_wakeMsg),
            if (s.voiceId.relearn && !s.voiceId.learned)
              _note('🎙️ Yura got sharper ears! Teach her your voice once more (8 short lines), so she knows it the new way.'),
            _switch('🎙️ Only answer my voice', st.onlyMyVoice && s.voiceId.learned, (v) async {
              if (v && !s.voiceId.learned) {
                // After an update she re-learns: still only Hiro (his PIN).
                if (s.voiceId.relearn && !await askPin(context, s, 'PIN to teach her your voice', voiceOk: false)) return;
                await _learnVoice();
              } else {
                // Turning it off: only Hiro (his PIN).
                if (!v && !await askPin(context, s, 'PIN to let others talk to Yura', voiceOk: false)) return;
                st.onlyMyVoice = v;
                await _save();
              }
            },
                sub: s.voiceId.learned
                    ? 'She knows your voice and obeys only you: others are turned away (and she tells you). If she isn\'t sure, she asks you to say it again.'
                    : 'She learns your voice once (read 8 short lines), then obeys only you. It stays on this phone.'),
            if (s.voiceId.learned && s.voiceId.problem.isNotEmpty) _note('⚠️ The voice checker isn\'t working: ${s.voiceId.problem}'),
            if (s.voiceId.learned && s.voiceId.recent.isNotEmpty)
              _note('Last voice checks (you score about 0.4 and up): ${s.voiceId.recent.map((r) => '${r.score.toStringAsFixed(2)} ${switch (r.verdict) { VoiceVerdict.him => '✓', VoiceVerdict.unsure => '?', VoiceVerdict.stranger => '✗' }}').join('  ·  ')}'),
            if (s.voiceId.learned)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  // (Only Hiro: otherwise someone could teach her their own voice.)
                  onPressed: () async {
                    if (await askPin(context, s, 'PIN to teach her your voice again', voiceOk: false)) await _learnVoice();
                  },
                  child: const Text('Learn my voice again'),
                ),
              ),
            _switch('Hands-free talking', st.handsFree, (v) {
              st.handsFree = v;
              _save();
            }, sub: 'After she answers, she listens again. Say "bye" or go quiet to stop.'),
            _switch('☀️ Morning brief', st.morningBrief, (v) {
              st.morningBrief = v;
              _save();
            }, sub: 'At 7 am: weather, Bhutan, world and tech news (from news sites).'),
            _dropdown('🎵 Music plays in', st.musicApp, const {'': 'Auto (phone\'s songs first)', 'phone': 'Phone\'s Music app (saved songs)', 'spotify': 'Spotify', 'ytmusic': 'YouTube Music', 'youtube': 'YouTube'}, (v) {
              st.musicApp = v ?? '';
              _save();
            }),
            _switch('🌙 Night wrap-up', st.nightWrap, (v) {
              st.nightWrap = v;
              _save();
            }, sub: 'At 9:30 pm: your day in a few lines (tasks, focus, money, habits) and plans for tomorrow.'),
            _switch('Show her words on screen', st.wordsOnScreen, (v) {
              st.wordsOnScreen = v;
              _save();
            }, sub: 'Off: her screen stays clean; everything she says is in 💬 Chat.'),
            _switch('🔊 Speak out loud', st.voiceout, (v) {
              st.voiceout = v;
              _save();
            }, sub: 'Off: she only writes her answers.'),
            _dropdown('Her kira', st.outfit, const {'auto': 'On special days', 'kira': 'Always', 'usual': 'Never'}, (v) {
              st.outfit = v ?? 'auto';
              _save();
            }),
            _switch('🎄 Decorate her room on special days', st.festive, (v) {
              st.festive = v;
              _save();
            }, sub: 'Christmas lights, New Year fireworks, Losar prayer flags, National Day flags, birthday balloons…'),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('🎂 Your birthday'),
              subtitle: Text(st.birthday.isEmpty ? 'Not set: she celebrates you with balloons that day' : _niceBirthday(st.birthday)),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: () async {
                final now = DateTime.now();
                final parts = st.birthday.split('-');
                final initial = parts.length == 2 ? DateTime(2000, int.parse(parts[0]), int.parse(parts[1])) : DateTime(2000, now.month, now.day);
                final d = await showDatePicker(
                  context: context,
                  initialDate: initial,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2000, 12, 31),
                  helpText: 'Your birthday (day and month)',
                );
                if (d == null) return;
                st.birthday = '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
                await _save();
              },
            ),
          ]),
          // ---------------- 2. Brain & keys ----------------
          _card('🧠 BRAIN & KEYS', [
            _note('⚡ Groq key: ${_masked(st.groqKey)}. Free. Used for everyday chat, hearing you, and her backup voice.'),
            Row(
              children: [
                Expanded(
                  child: TextField(controller: _groqKey, obscureText: true, decoration: inputStyle('Paste a new Groq key (gsk_…)', glow)),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Paste',
                  icon: const Icon(Icons.content_paste_rounded),
                  onPressed: () async {
                    _groqKey.text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
                  },
                ),
                OutlinedButton(onPressed: () => _setKey('groq', _groqKey.text), child: const Text('Save')),
              ],
            ),
            Wrap(
              spacing: 4,
              children: [
                TextButton(onPressed: () => s.launcher.openUrl('https://console.groq.com/keys'), child: const Text('Get a free Groq key ↗')),
                TextButton(
                  onPressed: st.groqKey.isEmpty
                      ? null
                      : () async {
                          setState(() => _keyMsg = 'Testing Groq…');
                          final err = await testGroq(st);
                          setState(() => _keyMsg = err == null ? 'Groq test passed ✓ Groq is answering.' : 'Groq test failed. Screenshot this for your builder:\n$err');
                        },
                  child: const Text('Test Groq'),
                ),
              ],
            ),
            const Divider(height: 18),
            _note('🔎 Gemini key: ${_masked(st.key)}. Free. Used for Google searches (prices, scores, "latest…") and her first voice.'),
            Row(
              children: [
                Expanded(
                  child: TextField(controller: _geminiKey, obscureText: true, decoration: inputStyle('Paste a new Gemini key', glow)),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Paste',
                  icon: const Icon(Icons.content_paste_rounded),
                  onPressed: () async {
                    _geminiKey.text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
                  },
                ),
                OutlinedButton(onPressed: () => _setKey('gemini', _geminiKey.text), child: const Text('Save')),
              ],
            ),
            Wrap(
              spacing: 4,
              children: [
                TextButton(onPressed: () => s.launcher.openUrl('https://aistudio.google.com/apikey'), child: const Text('Get a free key ↗')),
                TextButton(
                  onPressed: st.key.isEmpty
                      ? null
                      : () async {
                          setState(() => _keyMsg = 'Testing my brain…');
                          final err = await testGemini(st);
                          await s.saveSettings();
                          setState(
                            () => _keyMsg = err == null
                                ? 'Brain test passed ✓ Gemini (${st.model}) is answering.'
                                : 'Brain test failed. Screenshot this for your builder:\n$err',
                          );
                        },
                  child: const Text('Test my brain'),
                ),
              ],
            ),
            if (_keyMsg.isNotEmpty) _note(_keyMsg),
            _note(
              '📊 Answered today: ${usageToday.isEmpty ? 'none yet' : usageToday.entries.map((e) => '${e.key} ${e.value}').join(' · ')}.'
              '${refusedToday > 0 ? ' Tried but Google said no: $refusedToday (when one model is used up she tries the next, so one message can count several times).' : ''}'
              ' Google\'s free day restarts about 1–2 pm Bhutan time; Groq\'s limits refill through the day.',
            ),
            _note('🗣️ Natural voice: ${s.voiceStatus()}. Short lines she says often are kept on the phone, so they don\'t use the free limit again.'),
            const SizedBox(height: 6),
            const SizedBox(height: 6),
            _note(st.pinHash != null
                ? (s.voiceId.learned
                    ? '🔐 PIN is on. Your voice is the key: when Yura or Settings opens she listens, just talk. The PIN is the backup (and always needed to turn "Only answer my voice" off).'
                    : '🔐 PIN is on: asked when Yura opens and before Settings. Teach her your voice and your voice will open them instead.')
                : '🔐 No PIN set. Set one so nobody can change her settings.'),
            Row(
              children: [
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
              ],
            ),
            if (_pinMsg.isNotEmpty) _note(_pinMsg),
          ]),
          // ---------------- 3. Privacy & permissions ----------------
          _card('🔒 PRIVACY & PERMISSIONS', [
            if (isAndroid) ...[
              OutlinedButton.icon(
                icon: const Icon(Icons.settings_rounded, size: 18),
                label: const Text('All of Yura\'s phone permissions'),
                onPressed: () => s.phone.openPermission('app'),
              ),
              if (_wakeMsg.startsWith('Opening phone')) _note(_wakeMsg),
            ],
            _switch(
              '📍 Follow my location',
              st.followLocation,
              (v) async {
                st.followLocation = v;
                await _save();
                if (v) await s.updateLocation();
                if (!v) await _phoneOff('app', 'Permissions → Location → Don\'t allow');
                await s.refreshWeather();
                setState(() {});
              },
              sub: s.here.place.isNotEmpty
                  ? 'She knows you\'re in ${s.here.place}. Only the town name leaves the phone.'
                  : 'For weather and "near me". Only the town name leaves the phone.',
            ),
            _switch('🧸 Tiny Yura over other apps', st.miniYura, (v) async {
              if (v && !await s.mini.permitted()) {
                final ok = await s.mini.askPermission();
                if (!ok) return;
              }
              st.miniYura = v;
              await _save();
              if (!v) await _phoneOff('overlay', '"Display over other apps" for Yura');
            }, sub: 'Tap her to talk, drag her anywhere, long-press to hide. She hides in chats, banking and private apps.'),
            if (isAndroid)
              FutureBuilder<bool>(
                future: s.mini.permitted(),
                builder: (context, snap) => _status(
                  snap.data ?? false,
                  'Allowed over other apps',
                  'Not allowed over other apps yet',
                  button: 'Allow',
                  onTap: () async {
                    await s.mini.askPermission();
                    setState(() {});
                  },
                ),
              ),
            _switch('Tiny Yura knows which app is open', st.appAware, (v) async {
              st.appAware = v;
              await _save();
              if (!v) await _phoneOff('usage', '"Usage access" for Yura');
              setState(() {});
            }, sub: 'So she sits in the right place, hides in private apps and knows when reels are on. Only the app\'s name, never what\'s inside.'),
            if (isAndroid && st.appAware)
              FutureBuilder<bool>(
                future: s.phone.hasUsageAccess(),
                builder: (context, snap) => _status(
                  snap.data ?? false,
                  'Usage access allowed',
                  'Needs "Usage access"',
                  button: 'Allow',
                  onTap: () async {
                    await s.phone.openUsageAccess();
                    setState(() {});
                  },
                ),
              ),
            if (isAndroid) ...[
              const SizedBox(height: 4),
              const Text('📱 Yura touch helper (reels and typing)'),
              _note(
                'Reels: "Hey Yura, scroll", "go back", "like it", "keep scrolling". Messages: she types into the chat you have open and taps Send only after you say yes. She looks at the screen only while doing what you asked.',
              ),
              FutureBuilder<bool>(
                future: s.phone.touchReady(),
                builder: (context, snap) => Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    _status(
                      snap.data ?? false,
                      'Touch helper is on',
                      'Touch helper is off',
                      button: 'Turn on',
                      onTap: () async {
                        await s.phone.openTouchSettings();
                        setState(() {});
                      },
                    ),
                    if (snap.data ?? false)
                      TextButton(onPressed: () => s.phone.openPermission('touch'), child: const Text('Turn off')),
                  ],
                ),
              ),
              _note('In the page that opens: Installed apps (or Downloaded services) → Yura touch helper → On. (Already on from before? Turn it off and on once so she can type.)'),
              const SizedBox(height: 4),
              const Text('💬 Messages'),
              _note(
                'She sees new messages from WhatsApp, Messenger, Instagram, Telegram, SMS and Gmail. Ask "any new messages?" or "what did Karma say?". "Tell Karma I\'ll be late": she writes only "I\'ll be late", reads it to you and sends it only when you say yes.',
              ),
              FutureBuilder<bool>(
                future: s.phone.messagesReady(),
                builder: (context, snap) => _status(
                  snap.data ?? false,
                  'Message reading is on',
                  'Message reading is off',
                  button: 'Turn on',
                  onTap: () async {
                    await s.phone.openMessageAccess();
                    setState(() {});
                  },
                ),
              ),
              _note('In the page that opens: Yura message helper → Allow.'),
              _switch('Tell me who messaged', s.settings.tellMessages, (v) {
                s.settings.tellMessages = v;
                _save();
              }, sub: 'When a message comes, she tells you who it\'s from ("Hiro, Karma messaged you on WhatsApp").'),
              if (s.settings.tellMessages)
                _switch('📖 Read my messages aloud', s.settings.readMessages, (v) {
                  s.settings.readMessages = v;
                  _save();
                }, sub: 'She also reads what they wrote, so you know without picking up the phone, then you can answer by voice ("tell him I\'m coming"). Security codes are never read. Off: the name only, if people around you shouldn\'t hear.'),
              _switch('🔒 Lock-screen Yura', s.settings.lockYura, (v) {
                s.settings.lockYura = v;
                _save();
              }, sub: 'Say "Hey Yura" while your phone is locked: the screen lights up and she answers over the lock screen. Only Yura shows (no chats); apps and messages ask you to unlock first. Off: she still answers by voice, with the screen off.'),
            ],
            _switch('👀 Watch with me', s.watching, (v) async {
              if (v) {
                final ok = await s.startWatching();
                setState(() => _wakeMsg = ok ? 'Watching with you ✓ Open your anime or reels!' : 'Android didn\'t allow it. Tap "Start now" when it asks.');
              } else {
                await s.stopWatching();
              }
              setState(() {});
            }, sub: 'Tiny Yura reacts to videos and reels only. Never chats, browsers, banking or other apps. Android asks you each time.'),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton(onPressed: () => s.alarms.askPermissions(), child: const Text('Allow notifications & alarms')),
                if (isAndroid) TextButton(onPressed: () => s.phone.openPermission('notifications'), child: const Text('Turn off notifications')),
              ],
            ),
          ]),
          // ---------------- Advanced ----------------
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Center(
              child: TextButton.icon(
                onPressed: () => setState(() => _advanced = !_advanced),
                icon: Icon(_advanced ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                label: Text(_advanced ? 'Show less' : 'More ▸'),
              ),
            ),
          ),
          if (_advanced) ...[
            _section('💙 Personality', [
              _dropdown('Roast level', st.roast, const {'mild': '🌶️ Mild', 'medium': '🌶️🌶️ Medium', 'nomercy': '🌶️🌶️🌶️ No mercy'}, (v) {
                st.roast = v ?? 'medium';
                _save();
              }),
              _switch('🗣️ Free talk', st.freeTalk, (v) {
                st.freeTalk = v;
                _save();
                setState(() {});
              }, sub: 'Talks like a real friend: blunt, her own opinions, adult topics, no lectures. Phone safety rules stay.'),
              if (st.freeTalk)
                _switch('🤬 Swearing', st.swearing, (v) {
                  st.swearing = v;
                  _save();
                  setState(() {});
                }, sub: 'Casual swearing when the mood fits. Never when you\'re sad.'),
              _sub('📝 Your rules for Yura'),
              _note('She always follows these. You can also just tell her, e.g. "stop using emojis".'),
              for (final (i, r) in st.rules.indexed)
                _item('${i + 1}. $r', 'Delete', () {
                  st.rules.removeAt(i);
                  _save();
                }),
              Row(
                children: [
                  Expanded(
                    child: TextField(controller: _rule, decoration: inputStyle('Add a rule, e.g. Call me Chief', glow)),
                  ),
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
                ],
              ),
              _sub('⭐ Her wishlist'),
              if (st.wishlist.isEmpty) _note('Empty.'),
              for (final (i, w) in st.wishlist.indexed)
                _item('${i + 1}. $w', 'Delete', () {
                  st.wishlist.removeAt(i);
                  _save();
                }),
            ], summary: 'Roast ${st.roast} · ${st.rules.length} rules · ${st.wishlist.length} wishes'),
            _section('📦 Backup for a new phone', [
              _note('Saves your chats, reminders, money, habits, memories, places and settings in one file. '
                  'On the new phone: install Yura, tap Restore and pick that file. Your keys and PIN are never in it (paste the keys again on the new phone).'),
              Wrap(spacing: 8, children: [
                TextButton(
                  onPressed: () async {
                    try {
                      final d = DateTime.now();
                      final name = 'yura-backup-${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}.json';
                      final saved = await FilePicker.saveFile(fileName: name, bytes: await backupBytes(), mimeType: 'application/json', dialogTitle: 'Save Yura backup');
                      setState(() => _backupMsg = saved == null ? '' : '✓ Backup saved ($name). Keep it somewhere safe, like Google Drive.');
                    } catch (e) {
                      setState(() => _backupMsg = "Couldn't save the backup: $e");
                    }
                  },
                  child: const Text('Make a backup'),
                ),
                TextButton(
                  onPressed: () async {
                    try {
                      final f = await FilePicker.pickFile(dialogTitle: 'Pick your Yura backup');
                      if (f == null) return;
                      final n = await restoreBackup(await f.readAsBytes());
                      setState(() => _backupMsg = n == null ? "That file isn't a Yura backup." : '✓ Restored! Yura closes in 3 seconds. Open her again to see everything.');
                      // Close, so nothing still open here writes over what was restored.
                      if (n != null && isAndroid) Future.delayed(const Duration(seconds: 3), () => exit(0));
                    } catch (e) {
                      setState(() => _backupMsg = "Couldn't restore: $e");
                    }
                  },
                  child: const Text('Restore'),
                ),
              ]),
              if (_backupMsg.isNotEmpty) _note(_backupMsg),
            ], summary: 'Move everything to a new phone'),
            _section('📚 What she knows', [
              _note('She saves lasting things you tell her. You can also say "forget that".'),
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
              _note('For "message Karma on WhatsApp" or "call Mom". Include the country code, e.g. +975…'),
              for (final c in st.contacts)
                _item('${c.name}  ${c.phone}', 'Delete', () {
                  st.contacts.remove(c);
                  _save();
                }),
              Row(
                children: [
                  Expanded(
                    child: TextField(controller: _cName, decoration: inputStyle('Name', glow)),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(controller: _cPhone, keyboardType: TextInputType.phone, decoration: inputStyle('+975 17…', glow)),
                  ),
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
                ],
              ),
            ], summary: '${s.life.memories.length} memories · ${st.contacts.length} contacts'),
            _section('🌦️ Weather & background', [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _city,
                      decoration: inputStyle(st.followLocation ? 'City (used when location is off)' : 'City for weather (Thimphu)', glow),
                    ),
                  ),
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
                ],
              ),
              if (_cityMsg.isNotEmpty) _note(_cityMsg),
              _dropdown('Living background (rain, snow, petals…)', st.fx, const {'on': 'On', 'light': 'Light (for slow phones)', 'off': 'Off'}, (v) {
                st.fx = v ?? 'on';
                _save();
              }),
            ], summary: "${st.followLocation ? 'Follows your location' : (st.city.isEmpty ? 'Thimphu' : st.city)} · effects ${st.fx}"),
          ],
          const SizedBox(height: 20),
          _note('Yura · app v0.6 · your keys, memories and chats stay on this device. Messages go only to the brain you choose.'),
        ],
      ),
    );
  }
}
