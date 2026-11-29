// Yura - Your Ultra Reliable Assistant 💜
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_state.dart';
import 'core/world.dart';
import 'ui/chat_panel.dart';
import 'ui/onboarding.dart';
import 'ui/pin.dart';
import 'ui/scene.dart';
import 'ui/settings_page.dart';
import 'ui/theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final s = YuraState();
  runApp(YuraApp(s: s));
  await s.init();
  // No PIN: say hello right away (with a PIN, hello comes after unlocking).
  if (!s.locked && (s.settings.hasBrain || s.settings.demoSkipped)) s.unlock();
}

class YuraApp extends StatelessWidget {
  final YuraState s;
  const YuraApp({super.key, required this.s});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final glow = s.loaded ? s.glow : const Color(0xFFA66BFF);
        return MaterialApp(
          title: 'Yura',
          debugShowCheckedModeBanner: false,
          theme: yuraTheme(glow),
          home: !s.loaded
              ? const _Splash()
              : (!s.settings.hasBrain && !s.settings.demoSkipped)
                  ? Onboarding(s: s)
                  : s.locked
                      ? Scaffold(body: PinPad(s: s, reason: 'Hi Hiro! Enter your PIN', onOk: s.unlock))
                      : Home(s: s),
        );
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class Home extends StatelessWidget {
  final YuraState s;
  const Home({super.key, required this.s});

  Future<void> _openSettings(BuildContext context) async {
    if (!await askPin(context, s, 'PIN to open Settings')) return;
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ListenableBuilder(listenable: s, builder: (_, _) => SettingsPage(s: s))));
  }

  @override
  Widget build(BuildContext context) {
    // Keyboard (laptop / phone with keyboard): Space talks, Esc stops,
    // but only when Hiro isn't typing in a text box.
    return Focus(
        autofocus: true,
        onKeyEvent: (node, e) {
          if (e is! KeyDownEvent) return KeyEventResult.ignored;
          final ctx = FocusManager.instance.primaryFocus?.context;
          final typing = ctx != null && (ctx.widget is EditableText || ctx.findAncestorStateOfType<EditableTextState>() != null);
          if (e.logicalKey == LogicalKeyboardKey.escape) {
            s.stopAll();
            return KeyEventResult.handled;
          }
          if (e.logicalKey == LogicalKeyboardKey.space && !typing) {
            s.talk();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Scaffold(
          body: LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth >= 900;
            final chat = ChatPanel(s: s, onSettings: () => _openSettings(context));
            if (wide) {
              const avatarX = 0.38;
              return Stack(fit: StackFit.expand, children: [
                Scene(s: s, avatarX: avatarX),
                _TopBar(s: s, onSettings: () => _openSettings(context)),
                _Talk(s: s, avatarX: avatarX),
                Positioned(top: 70, right: 18, bottom: 18, width: 390, child: chat),
              ]);
            }
            return Column(children: [
              Expanded(
                flex: 11,
                child: Stack(fit: StackFit.expand, children: [
                  Scene(s: s, avatarX: 0.5),
                  _TopBar(s: s, onSettings: () => _openSettings(context)),
                  _Talk(s: s, avatarX: 0.5),
                ]),
              ),
              Expanded(flex: 10, child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 8), child: chat))),
            ]);
          }),
        ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final YuraState s;
  final VoidCallback onSettings;
  const _TopBar({required this.s, required this.onSettings});
  @override
  Widget build(BuildContext context) {
    final w = s.weather;
    final chip = '${Weather.iconFor(s.weatherKind, s.time)}${w.temp != null && s.testWeather.isEmpty ? ' ${w.temp}°' : ''} ${w.city}';
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 0),
          child: Row(children: [
            Icon(Icons.spa_outlined, color: s.glow, shadows: [Shadow(color: s.glow, blurRadius: 10)]),
            const SizedBox(width: 8),
            const Text('Yura', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, shadows: [Shadow(color: Colors.black54, blurRadius: 10)])),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: YuraColors.glass, borderRadius: BorderRadius.circular(99), border: Border.all(color: YuraColors.line)),
              child: Text(chip, style: const TextStyle(fontSize: 12.5)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Caption and "listening" under Yura.
class _Talk extends StatelessWidget {
  final YuraState s;
  final double avatarX;
  const _Talk({required this.s, required this.avatarX});
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final width = (box.maxWidth * 0.9).clamp(0.0, 460.0);
      return Stack(children: [
        Positioned(
          left: box.maxWidth * avatarX - width / 2,
          width: width,
          bottom: 22,
          child: IgnorePointer(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (s.listening)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(color: YuraColors.glass, borderRadius: BorderRadius.circular(99), border: Border.all(color: s.glow), boxShadow: [BoxShadow(color: s.glow.withValues(alpha: 0.4), blurRadius: 18)]),
                  child: Text(s.partial.isEmpty ? '🎤 Listening…' : s.partial, style: const TextStyle(fontSize: 14)),
                ),
              AnimatedOpacity(
                opacity: s.captionOn && !s.listening ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                child: Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  constraints: const BoxConstraints(maxHeight: 140),
                  decoration: BoxDecoration(color: YuraColors.glass, borderRadius: BorderRadius.circular(16), border: Border.all(color: YuraColors.line)),
                  child: Text(s.caption, textAlign: TextAlign.center, overflow: TextOverflow.fade, style: const TextStyle(fontSize: 15.5, height: 1.4)),
                ),
              ),
              if (!s.captionOn && !s.listening && !s.speaking && s.chat.where((c) => c.role == 'hiro').isEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: YuraColors.glass, borderRadius: BorderRadius.circular(99), border: Border.all(color: YuraColors.line)),
                  child: const Text('Tap Yura or the mic to talk', style: TextStyle(color: YuraColors.muted, fontSize: 13)),
                ),
            ]),
          ),
        ),
      ]);
    });
  }
}
