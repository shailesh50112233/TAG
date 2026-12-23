import 'package:material_ui/material_ui.dart';

/// Tag's visual language: a bright sunflower-yellow brand field, a deep
/// "go" green for actions, chunky bold type and clean white cards — fast,
/// friendly, quick-commerce energy.
class TagColors {
  static const yellow = Color(0xFFF8CB46);
  static const yellowSoft = Color(0xFFFFF4CC);
  static const brand = Color(0xFF0C831F); // action green
  static const brandDeep = Color(0xFF07631A);
  static const brandSoft = Color(0xFFE8F5EA);
  static const blue = Color(0xFF256FEF); // highlights, Hindi samples
  static const banner = Color(0xFF0E3B2E); // dark hero banner
  static const bannerEdge = Color(0xFF6B0F14);

  static const paper = Color(0xFFFFFFFF);
  static const paperDim = Color(0xFFF5F6F1);
  static const ink = Color(0xFF1C1C1C);
  static const inkSoft = Color(0xFF666666);
  static const line = Color(0xFFE8E8E8);

  static const night = Color(0xFF121212);
  static const nightRaised = Color(0xFF1E1F1D);
  static const nightLine = Color(0xFF2E2F2C);
  static const nightText = Color(0xFFF1F1EC);
  static const nightSoft = Color(0xFFA8A8A2);

  static const success = Color(0xFF0C831F);
  static const danger = Color(0xFFD7263D);
}

class TagTheme {
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final dark = b == Brightness.dark;
    final bg = dark ? TagColors.night : TagColors.paperDim;
    final surface = dark ? TagColors.nightRaised : Colors.white;
    final text = dark ? TagColors.nightText : TagColors.ink;
    final soft = dark ? TagColors.nightSoft : TagColors.inkSoft;
    final line = dark ? TagColors.nightLine : TagColors.line;

    final scheme = ColorScheme(
      brightness: b,
      primary: TagColors.brand,
      onPrimary: Colors.white,
      secondary: TagColors.yellow,
      onSecondary: TagColors.ink,
      error: TagColors.danger,
      onError: Colors.white,
      surface: surface,
      onSurface: text,
      surfaceContainerHighest: dark ? TagColors.nightLine : TagColors.paperDim,
      outline: line,
      onSurfaceVariant: soft,
    );

    TextStyle s(double size, FontWeight w, {Color? c, double h = 1.3}) =>
        TextStyle(fontFamily: 'Outfit', fontSize: size, fontWeight: w, color: c ?? text, height: h, letterSpacing: -0.2);

    final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b, fontFamily: 'Outfit');
    return base.copyWith(
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      }),
      scaffoldBackgroundColor: bg,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: s(20, FontWeight.w800),
      ),
      textTheme: base.textTheme.apply(bodyColor: text, displayColor: text).copyWith(
            displaySmall: s(32, FontWeight.w900, h: 1.1),
            headlineSmall: s(22, FontWeight.w800, h: 1.2),
            titleLarge: s(19, FontWeight.w800),
            titleMedium: s(16, FontWeight.w700),
            bodyLarge: s(16, FontWeight.w500, h: 1.4),
            bodyMedium: s(14, FontWeight.w500, c: soft, h: 1.4),
            bodySmall: s(12.5, FontWeight.w500, c: soft),
            labelSmall: s(11.5, FontWeight.w700, c: soft),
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
          backgroundColor: TagColors.brand,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 54),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: 'Outfit', fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: TagColors.brand,
          minimumSize: const Size(0, 44),
          side: const BorderSide(color: TagColors.brand, width: 1.4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontFamily: 'Outfit', fontSize: 15, fontWeight: FontWeight.w800),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: line)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: line)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: TagColors.brand, width: 1.4)),
        hintStyle: TextStyle(color: soft, fontWeight: FontWeight.w500),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (st) => st.contains(WidgetState.selected) ? Colors.white : soft),
        trackColor: WidgetStateProperty.resolveWith(
            (st) => st.contains(WidgetState.selected) ? TagColors.brand : line),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
    );
  }
}
