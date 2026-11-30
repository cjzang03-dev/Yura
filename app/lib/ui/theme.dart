import 'package:material_ui/material_ui.dart';

class YuraColors {
  static const bg = Color(0xFF07060D);
  static const glass = Color(0xE6100D1C);
  static const glass2 = Color(0xD91E1930);
  static const field = Color(0x0DFFFFFF);
  static const line = Color(0x17FFFFFF);
  static const text = Color(0xFFEFECF8);
  static const muted = Color(0xFFA59FC0);
}

ThemeData yuraTheme(Color glow) => ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: YuraColors.bg,
      colorScheme: ColorScheme.dark(primary: glow, secondary: glow, surface: const Color(0xFF12101C)),
      useMaterial3: true,
      textTheme: const TextTheme().apply(bodyColor: YuraColors.text, displayColor: YuraColors.text),
      dividerColor: YuraColors.line,
    );

InputDecoration inputStyle(String hint, Color glow) => InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: YuraColors.field,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: YuraColors.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: YuraColors.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: glow)),
    );
