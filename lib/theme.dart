import 'package:material_ui/material_ui.dart';

/// Tag's visual language: warm paper neutrals, a clay/terracotta accent and
/// a serif display face — calm, readable and assistant-like.
class TagColors {
  static const clay = Color(0xFFD97757);
  static const clayDeep = Color(0xFFC15F3C);
  static const paper = Color(0xFFFAF9F5);
  static const paperDim = Color(0xFFF0EEE6);
  static const ink = Color(0xFF1F1E1D);
  static const inkSoft = Color(0xFF5E5D59);
  static const line = Color(0xFFE3DFD3);

  static const night = Color(0xFF1F1E1D);
  static const nightRaised = Color(0xFF2A2927);
  static const nightLine = Color(0xFF3A3936);
  static const nightText = Color(0xFFEDEAE0);
  static const nightSoft = Color(0xFFA6A39A);

  static const success = Color(0xFF5B8C5A);
  static const danger = Color(0xFFB5483B);
}

class TagTheme {
  static const _serif = 'serif';

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final dark = b == Brightness.dark;
    final bg = dark ? TagColors.night : TagColors.paper;
    final surface = dark ? TagColors.nightRaised : Colors.white;
    final text = dark ? TagColors.nightText : TagColors.ink;
    final soft = dark ? TagColors.nightSoft : TagColors.inkSoft;
    final line = dark ? TagColors.nightLine : TagColors.line;

    final scheme = ColorScheme(
      brightness: b,
      primary: TagColors.clay,
      onPrimary: Colors.white,
      secondary: TagColors.clayDeep,
      onSecondary: Colors.white,
      error: TagColors.danger,
      onError: Colors.white,
      surface: surface,
      onSurface: text,
      surfaceContainerHighest: dark ? TagColors.nightLine : TagColors.paperDim,
      outline: line,
      onSurfaceVariant: soft,
    );

    final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
    return base.copyWith(
      scaffoldBackgroundColor: bg,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
            fontFamily: _serif, fontSize: 22, color: text, fontWeight: FontWeight.w500),
      ),
      textTheme: base.textTheme.apply(bodyColor: text, displayColor: text).copyWith(
            displaySmall: TextStyle(
                fontFamily: _serif, fontSize: 34, height: 1.15, color: text, fontWeight: FontWeight.w400),
            headlineSmall: TextStyle(
                fontFamily: _serif, fontSize: 24, height: 1.2, color: text, fontWeight: FontWeight.w500),
            titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: text),
            bodyLarge: TextStyle(fontSize: 16, height: 1.45, color: text),
            bodyMedium: TextStyle(fontSize: 14, height: 1.45, color: soft),
          ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16), side: BorderSide(color: line)),
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: TagColors.clay,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          minimumSize: const Size(0, 52),
          side: BorderSide(color: line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: line)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: line)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: const BorderSide(color: TagColors.clay, width: 1.4)),
        hintStyle: TextStyle(color: soft),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.white : soft),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? TagColors.clay : line),
      ),
    );
  }
}
