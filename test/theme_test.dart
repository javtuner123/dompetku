import 'dart:math';

import 'package:dompetku/core/theme.dart';
import 'package:dompetku/data/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  tearDown(() => C.palette = Palette.dark(AppAccent.sage.dark));

  test('teks terbaca di semua kombinasi tema', () {
    for (final a in AppAccent.values) {
      for (final m in [AppMode.light, AppMode.dark]) {
        final p = Palette.of(m, a, Brightness.dark);
        final why = '${m.name}/${a.name}';
        for (final ground in [p.bg, p.surface, p.surface2]) {
          expect(contrast(p.text, ground), greaterThan(7), reason: why);
          expect(contrast(p.muted, ground), greaterThan(4.5), reason: why);
          for (final c in [p.accent, p.mint, p.coral, p.peach]) {
            expect(contrast(c, ground), greaterThan(4.5), reason: '$why $c');
          }
        }
        for (final c in [p.accent, p.mint, p.coral, p.peach, p.sky]) {
          expect(contrast(p.on, c), greaterThan(4.5), reason: '$why $c');
        }
        // Teks kecil di kartu sisa uang (Beranda).
        for (final c in [p.accent, p.coral]) {
          final soft = Color.alphaBlend(p.on.withValues(alpha: 0.86), c);
          expect(contrast(soft, c), greaterThan(4.5), reason: '$why soft $c');
        }
      }
    }
  });

  test('ikuti HP, dan nilai simpanan tak dikenal kembali ke bawaan', () {
    expect(Palette.of(AppMode.system, AppAccent.laut, Brightness.light).isDark, false);
    expect(Palette.of(AppMode.system, AppAccent.laut, Brightness.dark).isDark, true);
    expect(AppMode.of(null), AppMode.dark);
    expect(AppAccent.of('ungu'), AppAccent.sage);
  });

  test('warna kategori mengikuti tema', () {
    final dark = categoryOf('makan').color;
    C.palette = Palette.light(AppAccent.laut.light);
    expect(categoryOf('makan').color, isNot(dark));
    expect(categoryOf('gaji').color, AppAccent.laut.light);
  });

  test('palet untuk widget berisi 9 warna', () {
    expect(C.palette.forWidget.split(',').map(int.parse).length, 9);
  });
}
