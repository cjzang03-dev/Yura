import 'package:material_ui/material_ui.dart';

/// Yura's colours. Dark mode (deep navy) or light mode (soft white),
/// switched by `YuraColors.light` (Settings: Auto / Dark / Light, or by voice).
class YuraColors {
  static bool light = false;
  static Color get bg => light ? const Color(0xFFF3F5FA) : const Color(0xFF0B1020);
  static Color get glass => light ? const Color(0xF2FFFFFF) : const Color(0xEB111727);
  static Color get glass2 => light ? const Color(0xFFFFFFFF) : const Color(0xFF172033);
  static Color get field => light ? const Color(0x0F1B2233) : const Color(0x0DFFFFFF);
  static Color get line => light ? const Color(0x1A1B2233) : const Color(0x1AFFFFFF);
  static Color get text => light ? const Color(0xFF1B2233) : const Color(0xFFE6EBF5);
  static Color get muted => light ? const Color(0xFF5B6890) : const Color(0xFF9AA8C6);
}

ThemeData yuraTheme(Color glow, {bool light = false}) {
  final scheme = light
      ? ColorScheme.light(primary: glow, secondary: glow, surface: const Color(0xFFFFFFFF))
      : ColorScheme.dark(primary: glow, secondary: glow, surface: const Color(0xFF131A2B));
  return ThemeData(
    brightness: light ? Brightness.light : Brightness.dark,
    scaffoldBackgroundColor: YuraColors.bg,
    colorScheme: scheme,
    useMaterial3: true,
    textTheme: const TextTheme().apply(bodyColor: YuraColors.text, displayColor: YuraColors.text),
    dividerColor: YuraColors.line,
  );
}

InputDecoration inputStyle(String hint, Color glow) => InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: YuraColors.field,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: YuraColors.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: YuraColors.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: glow)),
    );
