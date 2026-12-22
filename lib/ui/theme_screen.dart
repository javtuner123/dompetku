import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/app_state.dart';
import 'components.dart';

/// Pilih terang/gelap dan warna utama. Langsung diterapkan saat diketuk,
/// jadi halaman ini sekaligus menjadi contohnya.
class ThemeScreen extends StatelessWidget {
  const ThemeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const BackHeader('Tema'),
            const SectionTitle('Tampilan'),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<AppMode>(
                showSelectedIcon: false,
                segments: [
                  for (final m in AppMode.values)
                    ButtonSegment(value: m, label: Text(m.label)),
                ],
                selected: {st.themeMode},
                onSelectionChanged: (v) => st.setTheme(mode: v.first),
              ),
            ),
            if (st.themeMode == AppMode.system)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Berganti sendiri mengikuti mode gelap di HP-mu.',
                    style: T.body(13.5, color: C.muted)),
              ),
            const SectionTitle('Warna utama'),
            Bento(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (final a in AppAccent.values) ...[
                  if (a.index > 0)
                    Divider(height: 1, indent: 58, endIndent: 16, color: C.stroke),
                  _row(st, a),
                ],
              ]),
            ),
            const SizedBox(height: 12),
            Text(
              'Hijau untuk uang masuk dan merah untuk uang keluar tidak ikut '
              'berubah. Widget di layar depan memakai tema yang sama.',
              style: T.body(13.5, color: C.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(AppState st, AppAccent a) {
    final sel = st.themeAccent == a;
    return Semantics(
      selected: sel,
      button: true,
      child: InkWell(
        onTap: () => st.setTheme(accent: a),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: C.palette.isDark ? a.dark : a.light,
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(a.label,
                  style: T.body(15.5, weight: sel ? FontWeight.w600 : FontWeight.w500)),
            ),
            if (sel) Icon(Icons.check_rounded, color: C.accent),
          ]),
        ),
      ),
    );
  }
}
