import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Tema Dompetku: gelap hangat, satu aksen.
///
/// Aturan warna (supaya tidak jadi hiasan):
/// - [accent] hanya untuk aksi utama dan pilihan aktif
/// - [mint] = uang masuk / aman, [coral] = uang keluar / masalah,
///   [peach] = perlu perhatian
/// - warna lain hanya untuk membedakan kategori
/// Tanpa gradasi, cahaya (glow), atau kaca buram.
class C {
  static const bg = Color(0xFF121513);
  static const surface = Color(0xFF1B1F1C);
  static const surface2 = Color(0xFF272C28);
  static const stroke = Color(0x17FFFFFF);
  static const text = Color(0xFFF0F0EA);
  static const muted = Color(0xFFABB0A7);
  static const faint = Color(0xFF868C83);

  static const accent = Color(0xFFCBD89F);
  static const lavender = Color(0xFFB4B8CF);
  static const coral = Color(0xFFE8967F);
  static const mint = Color(0xFF93CDA9);
  static const sky = Color(0xFF9ABBCB);
  static const peach = Color(0xFFE5BE88);
  static const pink = Color(0xFFD6A5B1);

  static const income = mint;
  static const expense = coral;
}

/// Satu keluarga huruf; hierarki dari ukuran & ketebalan. Angka memakai
/// lebar tetap supaya nominal sejajar di daftar.
class T {
  static const _tabular = [FontFeature.tabularFigures()];

  static TextStyle display(double size,
          {Color color = C.text, FontWeight weight = FontWeight.w600}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: -size * 0.02,
        height: 1.2,
        fontFeatures: _tabular,
      );

  static TextStyle body(double size,
          {Color color = C.text, FontWeight weight = FontWeight.w500}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.4,
        fontFeatures: _tabular,
      );

  static TextStyle label(double size, {Color color = C.muted}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: FontWeight.w500,
        color: color,
        fontFeatures: _tabular,
      );
}

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: C.bg,
    colorScheme: const ColorScheme.dark(
      primary: C.accent,
      onPrimary: Colors.black,
      secondary: C.accent,
      onSecondary: Colors.black,
      secondaryContainer: C.accent,
      onSecondaryContainer: Colors.black,
      surface: C.surface,
      onSurface: C.text,
      onSurfaceVariant: C.muted,
      outline: C.faint,
      outlineVariant: C.surface2,
      error: C.coral,
    ),
  );
  RoundedRectangleBorder round(double r) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
  return base.copyWith(
    textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme)
        .apply(bodyColor: C.text, displayColor: C.text),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.accent,
        foregroundColor: Colors.black,
        disabledBackgroundColor: C.surface2,
        disabledForegroundColor: C.faint,
        minimumSize: const Size(48, 48),
        textStyle: T.body(15, weight: FontWeight.w600),
        shape: round(14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.text,
        side: const BorderSide(color: C.faint),
        minimumSize: const Size(48, 48),
        textStyle: T.body(15, weight: FontWeight.w600),
        shape: round(14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: C.accent,
        minimumSize: const Size(48, 44),
        textStyle: T.body(14, weight: FontWeight.w600),
        shape: round(12),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        textStyle: WidgetStatePropertyAll(T.body(14, weight: FontWeight.w600)),
        shape: WidgetStatePropertyAll(round(14)),
        side: const WidgetStatePropertyAll(BorderSide(color: C.surface2)),
        backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? C.accent : C.surface),
        foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.black : C.text),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: C.surface2,
      selectedColor: C.accent,
      checkmarkColor: Colors.black,
      side: BorderSide.none,
      shape: round(12),
      labelStyle: T.body(13.5),
      secondaryLabelStyle: T.body(13.5, color: Colors.black),
    ),
    dialogTheme: DialogThemeData(backgroundColor: C.surface, shape: round(20)),
    popupMenuTheme: PopupMenuThemeData(color: C.surface2, shape: round(14)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface2,
      hintStyle: T.body(15, color: C.faint),
      labelStyle: T.body(15, color: C.muted),
      helperStyle: T.body(12.5, color: C.muted),
      helperMaxLines: 3,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      // Bukan OutlineInputBorder: labelnya jadi berada di dalam kotak.
      border: UnderlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.surface2,
      contentTextStyle: T.body(14),
      shape: round(14),
    ),
  );
}
