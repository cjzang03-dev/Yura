// First-time welcome: get the free Gemini key and paste it in one tap.
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../core/brain.dart';
import 'theme.dart';

class Onboarding extends StatefulWidget {
  final YuraState s;
  const Onboarding({super.key, required this.s});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  final _key = TextEditingController();
  String _status = '';
  bool _checking = false, _typing = false;

  Future<void> _use(String key) async {
    key = key.trim();
    // Google gives two kinds of key: the classic "AIza…" and the newer "AQ.…".
    if (!(key.startsWith('AIza') || key.startsWith('AQ.')) || key.length < 30) {
      setState(() => _status = "That doesn't look like a Gemini key. It should start with “AIza” or “AQ.”.");
      return;
    }
    setState(() {
      _checking = true;
      _status = 'Checking your key…';
    });
    final ok = await checkGeminiKey(key);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _checking = false;
        _status = key.startsWith('AQ.')
            ? "Google didn't accept this newer “AQ.” key. Try your “AIza…” key instead, or copy this one again."
            : "That key didn't work. Copy it again from Google AI Studio (no spaces) and try once more.";
      });
      return;
    }
    widget.s.settings.key = key;
    await widget.s.saveKeys();
    await widget.s.saveSettings();
    widget.s.unlock();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.isEmpty) {
      setState(() => _status = 'Nothing copied yet. Copy your key first, then tap Paste.');
      return;
    }
    await _use(text);
  }

  @override
  Widget build(BuildContext context) {
    final glow = widget.s.glow;
    return Scaffold(
      body: Stack(fit: StackFit.expand, children: [
        Image.asset('assets/yura/night_waking.webp', fit: BoxFit.cover),
        Container(color: const Color(0xB3070610)),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ClipOval(
                    child: SizedBox(
                      width: 120,
                      height: 120,
                      child: Transform.scale(scale: 1.7, alignment: const Alignment(0.05, -0.45), child: Image.asset('assets/yura/home_closeup_talk.webp', fit: BoxFit.cover, alignment: const Alignment(0.05, -0.55))),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Hi Hiro! I\'m Yura 💜', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(
                    'To think and talk properly, I need my free brain key from Google. It takes about a minute.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: YuraColors.muted, fontSize: 15, height: 1.4),
                  ),
                  const SizedBox(height: 22),
                  _Step(n: '1', text: 'Get your free key (sign in with Google → Create API key → Copy).', glow: glow),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => widget.s.launcher.openUrl('https://aistudio.google.com/apikey'),
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Get my free key'),
                      style: OutlinedButton.styleFrom(side: BorderSide(color: glow), padding: const EdgeInsets.symmetric(vertical: 14)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _Step(n: '2', text: 'Come back here and paste it.', glow: glow),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _checking ? null : _paste,
                      icon: const Icon(Icons.content_paste_rounded),
                      label: const Text('Paste key', style: TextStyle(fontWeight: FontWeight.w700)),
                      style: FilledButton.styleFrom(backgroundColor: glow, foregroundColor: const Color(0xFF120D1F), padding: const EdgeInsets.symmetric(vertical: 14)),
                    ),
                  ),
                  if (_typing) ...[
                    const SizedBox(height: 10),
                    TextField(controller: _key, obscureText: true, decoration: inputStyle('AIza… or AQ.…', glow), onSubmitted: _use),
                    const SizedBox(height: 6),
                    TextButton(onPressed: _checking ? null : () => _use(_key.text), child: const Text('Use this key')),
                  ] else
                    TextButton(onPressed: () => setState(() => _typing = true), child: const Text('Type it instead')),
                  if (_status.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(_status, textAlign: TextAlign.center, style: TextStyle(color: YuraColors.muted)),
                  ],
                  const SizedBox(height: 18),
                  Text('🔒 Your key stays in this device\'s secure vault. Never share it with anyone.',
                      textAlign: TextAlign.center, style: TextStyle(color: YuraColors.muted, fontSize: 12.5)),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () async {
                      widget.s.settings.demoSkipped = true;
                      await widget.s.saveSettings();
                      widget.s.unlock();
                    },
                    child: const Text('Try my demo first (no key)'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  final String n, text;
  final Color glow;
  const _Step({required this.n, required this.text, required this.glow});
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(radius: 12, backgroundColor: glow, child: Text(n, style: const TextStyle(color: Color(0xFF120D1F), fontWeight: FontWeight.w700, fontSize: 13))),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 14.5, height: 1.35))),
      ]);
}
