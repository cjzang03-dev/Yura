// Yura - Your Ultra Reliable Assistant 💜
import 'package:material_ui/material_ui.dart';
import 'dart:async';
import 'dart:math' show max, pi, sin;
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'app_state.dart';
import 'core/world.dart';
import 'ui/chat_panel.dart';
import 'ui/mini_overlay.dart';
import 'ui/onboarding.dart';
import 'ui/pin.dart';
import 'ui/yura_view.dart';
import 'ui/settings_page.dart';
import 'ui/theme.dart';

/// Tiny Yura's own little app, shown over other apps.
@pragma('vm:entry-point')
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MiniYuraApp());
}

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
        final glow = s.loaded ? s.glow : const Color(0xFF5B8CFF);
        YuraColors.light = s.loaded && !s.dark;
        return MaterialApp(
          title: 'Yura',
          debugShowCheckedModeBanner: false,
          theme: yuraTheme(glow, light: YuraColors.light),
          // Let a mouse drag the chat sheet too (laptop), not only fingers.
          scrollBehavior: const MaterialScrollBehavior().copyWith(dragDevices: PointerDeviceKind.values.toSet()),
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

class Home extends StatefulWidget {
  final YuraState s;
  const Home({super.key, required this.s});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  YuraState get s => widget.s;
  final _sheet = DraggableScrollableController();
  double _extent = 0.5; // how much of the screen the chat sheet covers
  bool _chatOpen = false; // false: full-screen Yura, just talk
  bool _typing = false; // open the chat with the keyboard up
  final _focusRequest = ValueNotifier(0); // keyboard button while the chat is open
  bool _controls = false; // the buttons show for 4 seconds after a tap
  Timer? _hideControls;

  void _showControls() {
    setState(() => _controls = true);
    _hideControls?.cancel();
    _hideControls = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _controls = false);
    });
  }

  @override
  void dispose() {
    _hideControls?.cancel();
    super.dispose();
  }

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
                YuraView(s: s),
                _TopBar(s: s, onSettings: () => _openSettings(context)),
                if (s.settings.wordsOnScreen) _Talk(s: s, avatarX: avatarX),
                Positioned(top: 70, right: 18, bottom: 18, width: 390, child: chat),
              ]);
            }
            // Phone: Yura fills the whole screen and you just talk.
            // The keyboard button (or chat button) pulls up the chat sheet.
            final h = box.maxHeight;
            void openChat({bool type = false, int tab = 0}) {
              setState(() {
                s.tab = tab;
                _typing = type;
                _chatOpen = true;
                _extent = tab == 1 ? 0.75 : 0.5;
              });
            }

            void close() {
              FocusManager.instance.primaryFocus?.unfocus();
              setState(() => _chatOpen = false);
            }

            final topBar = _TopBar(
              s: s,
              chatOpen: _chatOpen,
              onSettings: () {
                _hideControls?.cancel();
                setState(() => _controls = false);
                _openSettings(context);
              },
              onKeyboard: () {
                if (_chatOpen) {
                  setState(() => s.tab = 0);
                  _focusRequest.value++;
                } else {
                  openChat(type: true);
                }
              },
              onChat: () {
                setState(() => _controls = false);
                _chatOpen ? close() : openChat(type: true); // opens with the keyboard ready
              },
              onToday: () {
                if (!_chatOpen) {
                  setState(() => _controls = false);
                  return openChat(tab: 1);
                }
                setState(() => s.tab = s.tab == 1 ? 0 : 1);
                if (_extent < 0.6) _sheet.animateTo(0.75, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
              },
            );
            if (!_chatOpen) {
              // Just Yura. No buttons, no words: tap shows the buttons for 4 seconds,
              // a long press talks (or say "Hey Yura").
              return Stack(fit: StackFit.expand, children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _showControls,
                  onDoubleTap: s.poke, // asleep: wakes up drowsy in pajamas
                  onLongPress: () => s.listening || s.speaking ? s.stopAll() : s.talk(),
                  child: YuraView(s: s),
                ),
                IgnorePointer(
                  ignoring: !_controls,
                  child: AnimatedOpacity(opacity: _controls ? 1 : 0, duration: const Duration(milliseconds: 350), child: Stack(fit: StackFit.expand, children: [topBar])),
                ),
                if (s.settings.wordsOnScreen) Positioned(left: 0, right: 0, top: 0, bottom: 24, child: SafeArea(top: false, child: _Talk(s: s, avatarX: 0.5))),
                // Always clear what's happening: listening, what she heard, thinking, or didn't hear.
                if (!s.settings.wordsOnScreen) Positioned(left: 16, right: 16, bottom: 0, child: SafeArea(top: false, child: _Status(s: s))),
              ]);
            }

            return Stack(fit: StackFit.expand, children: [
              // Her room grows when the chat is pulled down.
              Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: h * max(0.72, 1.14 - _extent),
                  child: YuraView(s: s)),
              Positioned(left: 0, right: 0, top: h * max(0.72, 1.14 - _extent), bottom: 0, child: ColoredBox(color: YuraColors.bg)),
              topBar,
              NotificationListener<DraggableScrollableNotification>(
                onNotification: (n) {
                  if ((n.extent - _extent).abs() > 0.01) setState(() => _extent = n.extent);
                  return false;
                },
                child: DraggableScrollableSheet(
                  controller: _sheet,
                  initialChildSize: _extent,
                  minChildSize: 0.12,
                  maxChildSize: 0.94,
                  builder: (context, ctl) => SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                      child: ChatPanel(
                        s: s,
                        onSettings: () => _openSettings(context),
                        sheet: ctl,
                        autofocus: _typing,
                        focusRequest: _focusRequest,
                        onClose: close,
                        onHandleDrag: (d) => _sheet.jumpTo((_sheet.size - d.delta.dy / h).clamp(0.12, 0.94)),
                        onHandleDragEnd: (d) {
                          final v = d.velocity.pixelsPerSecond.dy;
                          final now = _sheet.size;
                          // Pulled far down (or flicked down from low): back to full-screen Yura.
                          if (now < 0.3 || (v > 600 && now < 0.45)) return close();
                          final to = v < -400 ? 0.94 : v > 400 ? 0.5 : (now > 0.72 ? 0.94 : 0.5);
                          _sheet.animateTo(to, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ]);
          }),
        ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final YuraState s;
  final VoidCallback onSettings;
  final VoidCallback? onToday, onKeyboard, onChat;
  final bool chatOpen;
  const _TopBar({required this.s, required this.onSettings, this.onToday, this.onKeyboard, this.onChat, this.chatOpen = false});
  @override
  Widget build(BuildContext context) {
    final w = s.weather;
    final phone = onToday != null;
    final temp = w.temp != null && s.testWeather.isEmpty ? ' ${w.temp}°' : '';
    final chip = phone ? '${Weather.iconFor(s.weatherKind, s.time)}$temp' : '${Weather.iconFor(s.weatherKind, s.time)}$temp ${w.city}';
    final live = s.listening || s.speaking;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(phone ? 12 : 16, 10, 10, 0),
          child: Row(children: [
            Icon(Icons.spa_outlined, color: s.glow, shadows: [Shadow(color: s.glow, blurRadius: 10)]),
            if (!phone) ...[
              const SizedBox(width: 8),
              const Text('Yura', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, shadows: [Shadow(color: Colors.black54, blurRadius: 10)])),
            ],
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: YuraColors.glass, borderRadius: BorderRadius.circular(99), border: Border.all(color: YuraColors.line)),
              child: Text(chip, style: const TextStyle(fontSize: 12.5)),
            ),
            const Spacer(),
            // Phone: every button lives up here, so nothing covers Yura.
            if (phone) ...[
              // With "Hey Yura" on, he just says her name: no mic button (only Stop while she talks or listens).
              if (live || !s.settings.wakeWord) ...[
                _RoundButton(
                  icon: live ? Icons.stop_rounded : Icons.mic_rounded,
                  tooltip: live ? 'Stop' : 'Talk',
                  glow: s.glow,
                  active: s.listening,
                  onTap: live ? s.stopAll : s.talk,
                ),
                const SizedBox(width: 6),
              ],
              _RoundButton(icon: chatOpen ? Icons.keyboard_arrow_down_rounded : Icons.chat_bubble_outline_rounded, tooltip: chatOpen ? 'Hide chat' : 'Chat', glow: s.glow, onTap: onChat!),
              const SizedBox(width: 6),
              _RoundButton(icon: Icons.event_note_rounded, tooltip: 'Today', badge: s.life.tasks.where((t) => !t.done).length, glow: s.glow, onTap: onToday!),
              const SizedBox(width: 6),
              _RoundButton(icon: Icons.tune_rounded, tooltip: 'Settings', glow: s.glow, onTap: onSettings),
            ],
          ]),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final int badge;
  final Color glow;
  final VoidCallback onTap;
  final double size = 38;
  final bool active;
  const _RoundButton({required this.icon, required this.tooltip, required this.glow, required this.onTap, this.badge = 0, this.active = false});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Stack(clipBehavior: Clip.none, children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: active ? glow : YuraColors.glass,
                shape: BoxShape.circle,
                border: Border.all(color: active ? glow : YuraColors.line),
                boxShadow: active ? [BoxShadow(color: glow.withValues(alpha: 0.7), blurRadius: 16)] : null,
              ),
              child: Icon(icon, size: size / 2, color: active ? const Color(0xFF120D1F) : YuraColors.text),
            ),
            if (badge > 0)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(color: glow, borderRadius: BorderRadius.circular(99)),
                  child: Text('$badge', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF120D1F))),
                ),
              ),
          ]),
        ),
      );
}

/// Caption and "listening" under Yura.
/// A small bar at the bottom: 👂 listening (with a sound meter and the words
/// as she hears them), ✓ what she heard, 💭 thinking, 🙉 didn't hear you.
class _Status extends StatefulWidget {
  final YuraState s;
  const _Status({required this.s});
  @override
  State<_Status> createState() => _StatusState();
}

/// Wordless: a small sign at the bottom shows what she's doing.
///   blue bouncing bars → listening (they jump with your voice)
///   three purple dots  → thinking
///   pink waves         → answering
///   green tick         → heard you
///   orange ear         → didn't hear you
class _StatusState extends State<_Status> with SingleTickerProviderStateMixin {
  Timer? _tick;
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void initState() {
    super.initState();
    // Re-check every half second so "heard" and "didn't hear" fade out by themselves.
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _anim.dispose();
    super.dispose();
  }

  Widget _bars(Color c, double level) => AnimatedBuilder(
        animation: _anim,
        builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 5; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              width: 4.5,
              height: 6 + (8 + 10 * level) * (0.5 + 0.5 * sin(_anim.value * 2 * pi + i * 1.1)).abs(),
              decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
            ),
        ]),
      );

  Widget _dots(Color c) => AnimatedBuilder(
        animation: _anim,
        builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            Transform.translate(
              offset: Offset(0, -5 * max(0.0, sin(_anim.value * 2 * pi - i * 0.9))),
              child: Container(margin: const EdgeInsets.symmetric(horizontal: 3), width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final now = DateTime.now().millisecondsSinceEpoch;
    final heardRecently = s.heardText.isNotEmpty && now - s.heardAt < 2500;
    final missedRecently = s.missedAt > 0 && now - s.missedAt < 3000;
    const blue = Color(0xFF5AA8FF), purple = Color(0xFFB48CFF), pink = Color(0xFFFF8FC8), green = Color(0xFF4CCB8A), orange = Color(0xFFFFA24C);
    Widget? sign;
    Color ring = YuraColors.line;
    if (s.listening) {
      sign = Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.hearing_rounded, color: blue, size: 20), const SizedBox(width: 8), _bars(blue, s.hearLevel)]);
      ring = blue;
    } else if (s.busy) {
      sign = _dots(purple);
      ring = purple;
    } else if (missedRecently) {
      sign = const Icon(Icons.hearing_disabled_rounded, color: orange, size: 22);
      ring = orange;
    } else if (s.speaking) {
      sign = _bars(pink, 0.3);
      ring = pink;
    } else if (heardRecently) {
      sign = const Icon(Icons.check_circle_rounded, color: green, size: 22);
      ring = green;
    }
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: sign != null ? 1 : 0,
        duration: const Duration(milliseconds: 250),
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.only(bottom: 16),
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: YuraColors.glass2.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: ring, width: 1.6),
              boxShadow: [BoxShadow(color: ring.withValues(alpha: 0.35), blurRadius: 14)],
            ),
            child: Center(widthFactor: 1, child: sign ?? const SizedBox(width: 22)),
          ),
        ),
      ),
    );
  }
}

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
          bottom: 14,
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
                  child: Text(s.caption, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.35)),
                ),
              ),
            ]),
          ),
        ),
      ]);
    });
  }
}
