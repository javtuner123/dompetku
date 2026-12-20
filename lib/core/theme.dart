import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Palet "Neo-Bento Dark": latar hitam pekat, kartu bento membulat,
/// aksen neon lime + pastel (lavender, coral, mint). Terinspirasi tren
/// fintech UI di Dribbble/Behance & Instagram (2025–2026).
class C {
  static const bg = Color(0xFF0A0A0E);
  static const surface = Color(0xFF15151C);
  static const surface2 = Color(0xFF1E1E28);
  static const stroke = Color(0x14FFFFFF);
  static const text = Color(0xFFF5F5F7);
  static const muted = Color(0xFF8B8B9A);
  static const faint = Color(0xFF55556A);

  static const lime = Color(0xFFD4FF3A);
  static const lavender = Color(0xFFB9A6FF);
  static const coral = Color(0xFFFF7A6B);
  static const mint = Color(0xFF6BF0C3);
  static const sky = Color(0xFF7CC8FF);
  static const peach = Color(0xFFFFC78A);
  static const pink = Color(0xFFFF9BD2);

  static const income = mint;
  static const expense = coral;
}

class T {
  static TextStyle display(double size,
          {Color color = C.text, FontWeight weight = FontWeight.w700}) =>
      GoogleFonts.spaceGrotesk(
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: -size * 0.035,
        height: 1.05,
      );

  static TextStyle body(double size,
          {Color color = C.text, FontWeight weight = FontWeight.w500}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.35,
      );

  static TextStyle label(double size, {Color color = C.muted}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: FontWeight.w600,
        color: color,
        letterSpacing: 0.2,
      );
}

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: C.bg,
    colorScheme: const ColorScheme.dark(
      primary: C.lime,
      onPrimary: Colors.black,
      secondary: C.lavender,
      surface: C.surface,
      onSurface: C.text,
      error: C.coral,
    ),
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme)
        .apply(bodyColor: C.text, displayColor: C.text),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface2,
      hintStyle: T.body(15, color: C.faint),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.surface2,
      contentTextStyle: T.body(14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
