import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Pilihan terang/gelap oleh pengguna.
enum AppMode {
  system('Ikuti HP'),
  light('Terang'),
  dark('Gelap');

  final String label;
  const AppMode(this.label);
  static AppMode of(String? s) =>
      values.where((m) => m.name == s).firstOrNull ?? AppMode.dark;
}

/// Pilihan warna utama. Merah dan oranye sengaja tidak ada: keduanya
/// dipakai untuk pengeluaran dan masalah.
enum AppAccent {
  sage('Hijau', Color(0xFFCBD89F), Color(0xFF55651F)),
  laut('Biru laut', Color(0xFF9CC4E0), Color(0xFF1F5F8B)),
  toska('Toska', Color(0xFF8FD0C8), Color(0xFF1B6A63)),
  emas('Emas', Color(0xFFE3C27E), Color(0xFF7D5A0C)),
  mawar('Mawar', Color(0xFFE0A9B8), Color(0xFF9A3F5C)),
  netral('Hitam putih', Color(0xFFE4E4DE), Color(0xFF2C312D));

  final String label;
  final Color dark;
  final Color light;
  const AppAccent(this.label, this.dark, this.light);
  static AppAccent of(String? s) =>
      values.where((a) => a.name == s).firstOrNull ?? AppAccent.sage;
}

/// Semua warna satu tema.
class Palette {
  final bool isDark;
  final Color bg, surface, surface2, stroke, text, muted, faint;

  /// Warna teks/ikon di atas isian berwarna (tombol, pilihan aktif).
  final Color on;
  final Color accent;
  final Color lavender, coral, mint, sky, peach, pink, brown, cyan, yellow;

  const Palette.dark(this.accent)
      : isDark = true,
        bg = const Color(0xFF121513),
        surface = const Color(0xFF1B1F1C),
        surface2 = const Color(0xFF272C28),
        stroke = const Color(0x17FFFFFF),
        text = const Color(0xFFF0F0EA),
        muted = const Color(0xFFABB0A7),
        faint = const Color(0xFF868C83),
        on = const Color(0xFF000000),
        lavender = const Color(0xFFB4B8CF),
        coral = const Color(0xFFE8967F),
        mint = const Color(0xFF93CDA9),
        sky = const Color(0xFF9ABBCB),
        peach = const Color(0xFFE5BE88),
        pink = const Color(0xFFD6A5B1),
        brown = const Color(0xFFD9A47A),
        cyan = const Color(0xFFA6D4DE),
        yellow = const Color(0xFFE3D38E);

  const Palette.light(this.accent)
      : isDark = false,
        bg = const Color(0xFFF2F4F2),
        surface = const Color(0xFFFFFFFF),
        surface2 = const Color(0xFFE8ECE8),
        stroke = const Color(0x1A000000),
        text = const Color(0xFF1A1E1B),
        muted = const Color(0xFF525953),
        faint = const Color(0xFF666D67),
        on = const Color(0xFFFFFFFF),
        lavender = const Color(0xFF555B85),
        coral = const Color(0xFFAB3E27),
        mint = const Color(0xFF216B46),
        sky = const Color(0xFF2B627C),
        peach = const Color(0xFF825310),
        pink = const Color(0xFF934259),
        brown = const Color(0xFF7F4D29),
        cyan = const Color(0xFF1D6675),
        yellow = const Color(0xFF6D5A0D);

  factory Palette.of(AppMode mode, AppAccent accent, Brightness system) {
    final dark = mode == AppMode.dark ||
        (mode == AppMode.system && system == Brightness.dark);
    return dark ? Palette.dark(accent.dark) : Palette.light(accent.light);
  }

  /// Dibaca WidgetTheme.kt; urutannya harus sama.
  String get forWidget => [
        accent, on, mint, coral, text, muted, faint, surface, surface2, //
      ].map((c) => c.toARGB32()).join(',');
}

/// Warna tema yang sedang dipakai.
///
/// Aturan warna (supaya tidak jadi hiasan):
/// - [accent] hanya untuk aksi utama dan pilihan aktif
/// - [mint] = uang masuk / aman, [coral] = uang keluar / masalah,
///   [peach] = perlu perhatian
/// - warna lain hanya untuk membedakan kategori
/// Tanpa gradasi, cahaya (glow), atau kaca buram.
///
/// Nilainya bisa berganti saat aplikasi berjalan, jadi jangan disimpan di
/// `const` atau `static final`.
class C {
  static Palette palette = Palette.dark(AppAccent.sage.dark);

  static Color get bg => palette.bg;
  static Color get surface => palette.surface;
  static Color get surface2 => palette.surface2;
  static Color get stroke => palette.stroke;
  static Color get text => palette.text;
  static Color get muted => palette.muted;
  static Color get faint => palette.faint;
  static Color get on => palette.on;
  static Color get accent => palette.accent;
  static Color get lavender => palette.lavender;
  static Color get coral => palette.coral;
  static Color get mint => palette.mint;
  static Color get sky => palette.sky;
  static Color get peach => palette.peach;
  static Color get pink => palette.pink;
}

/// Warna kategori, mengikuti tema yang sedang dipakai.
enum Hue {
  peach, brown, sky, pink, lavender, coral, mint, cyan, yellow, muted, accent;

  Color get color => switch (this) {
        Hue.peach => C.palette.peach,
        Hue.brown => C.palette.brown,
        Hue.sky => C.palette.sky,
        Hue.pink => C.palette.pink,
        Hue.lavender => C.palette.lavender,
        Hue.coral => C.palette.coral,
        Hue.mint => C.palette.mint,
        Hue.cyan => C.palette.cyan,
        Hue.yellow => C.palette.yellow,
        Hue.muted => C.palette.muted,
        Hue.accent => C.palette.accent,
      };
}

/// Satu keluarga huruf; hierarki dari ukuran & ketebalan. Angka memakai
/// lebar tetap supaya nominal sejajar di daftar.
class T {
  static const _tabular = [FontFeature.tabularFigures()];

  static TextStyle display(double size,
          {Color? color, FontWeight weight = FontWeight.w600}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color ?? C.text,
        letterSpacing: -size * 0.02,
        height: 1.2,
        fontFeatures: _tabular,
      );

  static TextStyle body(double size,
          {Color? color, FontWeight weight = FontWeight.w500}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color ?? C.text,
        height: 1.4,
        fontFeatures: _tabular,
      );

  static TextStyle label(double size, {Color? color}) => GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: FontWeight.w500,
        color: color ?? C.muted,
        fontFeatures: _tabular,
      );
}

ThemeData buildTheme() {
  final scheme = C.palette.isDark ? const ColorScheme.dark() : const ColorScheme.light();
  final base = ThemeData(
    brightness: scheme.brightness,
    useMaterial3: true,
    scaffoldBackgroundColor: C.bg,
    colorScheme: scheme.copyWith(
      primary: C.accent,
      onPrimary: C.on,
      secondary: C.accent,
      onSecondary: C.on,
      secondaryContainer: C.accent,
      onSecondaryContainer: C.on,
      surface: C.surface,
      onSurface: C.text,
      onSurfaceVariant: C.muted,
      outline: C.faint,
      outlineVariant: C.surface2,
      error: C.coral,
      onError: C.on,
    ),
  );
  RoundedRectangleBorder round(double r) =>
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
  return base.copyWith(
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: _QuickFade()},
    ),
    textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme)
        .apply(bodyColor: C.text, displayColor: C.text),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.accent,
        foregroundColor: C.on,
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
        side: BorderSide(color: C.faint),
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
        side: WidgetStatePropertyAll(BorderSide(color: C.surface2)),
        backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? C.accent : C.surface),
        foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? C.on : C.text),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: C.surface2,
      selectedColor: C.accent,
      checkmarkColor: C.on,
      side: BorderSide.none,
      shape: round(12),
      labelStyle: T.body(13.5),
      secondaryLabelStyle: T.body(13.5, color: C.on),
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

/// Perpindahan layar: memudar singkat, tanpa geser atau zoom.
class _QuickFade extends PageTransitionsBuilder {
  const _QuickFade();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 120);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 90);

  @override
  Widget buildTransitions<R>(PageRoute<R> route, BuildContext context,
          Animation<double> animation, Animation<double> secondary, Widget child) =>
      FadeTransition(opacity: animation, child: child);
}
