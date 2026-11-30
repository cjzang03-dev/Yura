// Settings screen opens and every card unfolds without errors.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yura/app_state.dart';
import 'package:yura/core/settings.dart';
import 'package:yura/ui/settings_page.dart';
import 'package:yura/ui/theme.dart';

void main() {
  testWidgets('settings cards open', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    final s = YuraState()..settings = Settings();
    await t.pumpWidget(MaterialApp(theme: yuraTheme(const Color(0xFFA66BFF)), home: SettingsPage(s: s)));
    await t.pump();
    for (final title in ['🧠 Brain & security', '🗣️ Voice', '💜 Personality', '📚 What she knows', '🌍 World & reminders', '🧚 Tiny Yura & background']) {
      final f = find.text(title);
      await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
      await t.tap(f);
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull, reason: title);
    }
  });
}
