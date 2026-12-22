import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'components.dart';

/// Daftar kata yang diingat dari koreksi kategori. Bisa dihapus satu per satu.
class LearnedScreen extends StatelessWidget {
  const LearnedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final items = st.learned.reversed.toList();
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const BackHeader('Kata yang diingat'),
            const SizedBox(height: 8),
            Text(
              items.isEmpty
                  ? 'Belum ada. Kalau kategori yang ditebak salah, ganti saja saat '
                      'mencatat atau lewat Riwayat. Kata itu diingat untuk '
                      'berikutnya.'
                  : 'Diambil dari kategori yang kamu ganti. Hanya tersimpan di HP '
                      'ini, dan terhapus saat kamu keluar dari akun.',
              style: T.body(14.5, color: C.muted),
            ),
            if (items.isNotEmpty) ...[
              const SizedBox(height: 16),
              Bento(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  for (final (i, w) in items.indexed) ...[
                    if (i > 0)
                      Divider(height: 1, indent: 52, endIndent: 16, color: C.stroke),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                      child: Row(children: [
                        Icon(categoryOf(w.category).icon,
                            size: 20, color: categoryOf(w.category).color),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(w.key,
                                  style: T.body(15.5, weight: FontWeight.w600)),
                              Text(
                                '${w.type == TxType.income ? 'Pemasukan' : 'Pengeluaran'}, ${categoryOf(w.category).name}',
                                style: T.label(13),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Lupakan ${w.key}',
                          onPressed: () => st.forgetWord(w.key),
                          icon: Icon(Icons.close_rounded, color: C.muted),
                        ),
                      ]),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () async {
                    if (await confirmDelete(context,
                        title: 'Lupakan semua kata?',
                        body: 'Tebakan kategori kembali seperti semula. '
                            'Transaksimu tidak berubah.',
                        action: 'Lupakan semua')) {
                      await st.forgetAllWords();
                    }
                  },
                  child: Text('Lupakan semua', style: T.label(14, color: C.coral)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
