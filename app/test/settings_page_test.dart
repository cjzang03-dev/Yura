// Settings screen opens and every card unfolds without errors.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yura/app_state.dart';
import 'package:yura/core/settings.dart';
import 'package:yura/ui/settings_page.dart';
import 'package:yura/ui/theme.dart';

/// Scrolls the settings list (by its own position, so sliders and fields
/// under the finger can't stop it) until [f] is on screen.
Future<void> reveal(WidgetTester t, Finder f) async {
  final pos = t.state<ScrollableState>(find.ancestor(of: find.byType(SliverList).first, matching: find.byType(Scrollable)).first).position;
  for (var i = 0; i < 80 && f.evaluate().isEmpty; i++) {
    pos.jumpTo((pos.pixels + 250).clamp(0, pos.maxScrollExtent));
    await t.pump();
  }
  await t.ensureVisible(f);
  await t.pump();
}

void main() {
  testWidgets('settings cards open', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    final s = YuraState()..settings = Settings();
    await t.pumpWidget(MaterialApp(theme: yuraTheme(const Color(0xFFA66BFF)), home: SettingsPage(s: s)));
    await t.pump();
    for (final card in ['💙 YURA', '🧠 BRAIN & KEYS', '🔒 PRIVACY & PERMISSIONS']) {
      await reveal(t, find.text(card));
      expect(t.takeException(), isNull, reason: card);
    }
    final adv = find.text('Advanced ▸');
    await reveal(t, adv);
    await t.tap(adv);
    await t.pump(const Duration(milliseconds: 400));
    for (final title in ['🧠 Brain model', '🗣️ Voice & hearing', '💙 Personality', '📚 What she knows', '🌦️ Weather & background']) {
      final f = find.text(title);
      await reveal(t, f);
      await t.tap(f);
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull, reason: title);
    }
  });
}
