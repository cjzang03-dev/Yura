// The PIN pad: shown when Yura opens (if a PIN is set), before Settings,
// and before serious actions.
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import 'theme.dart';

class PinPad extends StatefulWidget {
  final YuraState s;
  final String reason;
  final VoidCallback onOk;
  final VoidCallback? onCancel;
  /// His voice can open it instead of the PIN (not for the most serious things).
  final bool voiceOk;
  const PinPad({super.key, required this.s, required this.reason, required this.onOk, this.onCancel, this.voiceOk = true});
  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _entered = '';
  String? _msg;
  bool _hearing = false;
  int _tries = 0;

  bool get _voice => widget.voiceOk && widget.s.voiceId.learned;

  @override
  void initState() {
    super.initState();
    // Hands-free: she listens for his voice at once, no tap needed.
    if (_voice) WidgetsBinding.instance.addPostFrameCallback((_) => _byVoice());
  }

  @override
  void dispose() {
    if (_hearing) widget.s.ear.finish(); // the PIN was typed: stop listening
    super.dispose();
  }

  /// His voice instead of the PIN (she tries a few times by herself).
  Future<void> _byVoice() async {
    if (!mounted || _hearing) return;
    setState(() {
      _hearing = true;
      _msg = '🎤 Just talk: say anything, like "Yura, it\'s me"';
    });
    final ok = await widget.s.voiceUnlock();
    if (!mounted) return;
    if (ok) {
      widget.onOk();
      return;
    }
    _tries++;
    setState(() {
      _hearing = false;
      _msg = _tries < 3 ? "Hm, say it again?" : "That didn't sound like you. Use the PIN, or tap the mic to try again.";
    });
    if (_tries < 3) {
      await Future.delayed(const Duration(milliseconds: 400));
      await _byVoice();
    } else {
      HapticFeedback.heavyImpact();
    }
  }
  final _focus = FocusNode();

  void _press(String k) {
    setState(() {
      _msg = null;
      if (k == '⌫') {
        if (_entered.isNotEmpty) _entered = _entered.substring(0, _entered.length - 1);
      } else if (k == '✓') {
        _submit();
      } else if (_entered.length < 6) {
        _entered += k;
        if (_entered.length == 6) _submit();
      }
    });
  }

  void _submit() {
    if (_entered.length >= 4 && widget.s.checkPin(_entered)) {
      widget.onOk();
    } else {
      HapticFeedback.heavyImpact();
      _entered = '';
      _msg = 'Wrong PIN. Try again.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final glow = widget.s.glow;
    return KeyboardListener(
      focusNode: _focus..requestFocus(),
      onKeyEvent: (e) {
        if (e is! KeyDownEvent) return;
        final c = e.character;
        if (c != null && RegExp(r'^\d$').hasMatch(c)) _press(c);
        if (e.logicalKey == LogicalKeyboardKey.backspace) _press('⌫');
        if (e.logicalKey == LogicalKeyboardKey.enter) _press('✓');
        if (e.logicalKey == LogicalKeyboardKey.escape) widget.onCancel?.call();
      },
      child: Container(
        color: const Color(0xE6070610),
        alignment: Alignment.center,
        child: Container(
          width: 320,
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
          decoration: BoxDecoration(
            color: const Color(0xFF12101C),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: YuraColors.line),
            boxShadow: [BoxShadow(color: glow.withValues(alpha: 0.35), blurRadius: 40)],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: glow, width: 2)),
              child: ClipOval(
                child: SizedBox(
                  width: 84,
                  height: 84,
                  child: Transform.scale(scale: 2.6, alignment: const Alignment(0.02, -0.62), child: Image.asset('assets/yura/home_standing.webp', fit: BoxFit.cover, alignment: const Alignment(0.02, -0.62))),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(_msg ?? widget.reason, style: TextStyle(color: YuraColors.muted), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < 6; i++)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: glow, width: 1.5), color: i < _entered.length ? glow : null),
                ),
            ]),
            const SizedBox(height: 14),
            for (final row in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9'], ['⌫', '0', '✓']])
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final k in row)
                  Padding(
                    padding: const EdgeInsets.all(5),
                    child: SizedBox(
                      width: 64,
                      height: 56,
                      child: OutlinedButton(
                        onPressed: () => _press(k),
                        style: OutlinedButton.styleFrom(side: BorderSide(color: YuraColors.line), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                        child: Text(k, style: TextStyle(fontSize: 20, color: YuraColors.text)),
                      ),
                    ),
                  ),
              ]),
            if (_voice)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: FilledButton.icon(
                  onPressed: _hearing
                      ? null
                      : () {
                          _tries = 0;
                          _byVoice();
                        },
                  icon: const Icon(Icons.mic),
                  label: Text(_hearing ? 'Listening…' : 'Use my voice'),
                ),
              ),
            if (widget.onCancel != null) TextButton(onPressed: widget.onCancel, child: const Text('Cancel')),
          ]),
        ),
      ),
    );
  }
}

/// Shows the PIN pad as a dialog. Returns true if the PIN was right (or no PIN set).
/// [voiceOk]: his voice is enough (she heard him in the last few minutes, or
/// he says something now). The most serious things (letting others give
/// orders, teaching her a voice) always need the PIN.
Future<bool> askPin(BuildContext context, YuraState s, String reason, {bool voiceOk = true}) async {
  if (s.settings.pinHash == null) return true;
  if (voiceOk && s.voiceId.heardHimLately) return true;
  final ok = await showDialog<bool>(
    context: context,
    barrierColor: Colors.transparent,
    builder: (ctx) => PinPad(s: s, reason: reason, voiceOk: voiceOk, onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
  );
  return ok ?? false;
}
