import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/transfers.dart';
import '../state/app_state.dart';
import 'components.dart';
import 'voice_sheets.dart' show balanceChange, showTransferSheet;

/// Judul kelompok hari; tahunnya ditulis bila bukan tahun ini.
String dayHeading(DateTime d) =>
    d.year == DateTime.now().year ? dayLabel(d) : '${dayLabel(d)} ${d.year}';

/// Satu baris pindah saldo.
class TransferTile extends StatelessWidget {
  final Transfer x;
  const TransferTile(this.x, {super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    return InkWell(
      onTap: () => showTransferDetail(context, x),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          IconTile(Icons.swap_horiz_rounded, color: C.muted),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${st.accountName(x.fromId)} ke ${st.accountName(x.toId)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(15, weight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                [x.note.isEmpty ? 'Pindah saldo' : x.note, timeLabel(x.at)].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.label(12),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          Text(rp(x.amount).replaceFirst('Rp ', ''),
              style: T.display(16, color: C.muted, weight: FontWeight.w600)),
        ]),
      ),
    );
  }
}

/// Rincian satu pindah saldo, dengan pilihan untuk membatalkannya.
Future<void> showTransferDetail(BuildContext context, Transfer x) async {
  final st = context.read<AppState>();
  final m = ScaffoldMessenger.maybeOf(context);
  final from = st.accountById(x.fromId), to = st.accountById(x.toId);
  final shared = x.note.startsWith('Tabungan bersama');
  final cancel = await showAppSheet<bool>(
    context,
    (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${rp(x.amount)} dari ${st.accountName(x.fromId)} ke ${st.accountName(x.toId)}',
          style: T.display(21)),
      const SizedBox(height: 4),
      Text('${dayHeading(x.at)}, ${timeLabel(x.at)}',
          style: T.body(13.5, color: C.muted)),
      if (x.note.isNotEmpty) ...[
        const SizedBox(height: 2),
        Text(x.note, style: T.body(13.5, color: C.muted)),
      ],
      const SizedBox(height: 18),
      if (from == null || to == null)
        Text(
          'Tidak bisa dibatalkan karena salah satu rekeningnya sudah dihapus.',
          style: T.body(13.5, color: C.muted),
        )
      else ...[
        Text('Kalau dibatalkan, saldonya kembali:', style: T.body(13.5, color: C.muted)),
        const SizedBox(height: 4),
        balanceChange(from.name, st.balances[from.id] ?? 0, x.amount),
        balanceChange(to.name, st.balances[to.id] ?? 0, -x.amount),
        if (shared) ...[
          const SizedBox(height: 8),
          Text('Setoran di tabungan bersama tidak ikut berubah.',
              style: T.body(13.5, color: C.peach)),
        ],
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: C.coral,
              side: BorderSide(color: C.coral),
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Batalkan pindah saldo'),
          ),
        ),
      ],
      const SizedBox(height: 4),
      SizedBox(
        width: double.infinity,
        child: TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Tutup'),
        ),
      ),
    ]),
  );
  if (cancel != true) return;
  final ok = await st.cancelTransfer(x);
  m?.showSnackBar(SnackBar(
    content: Text(ok
        ? 'Dibatalkan. Saldo ${st.accountName(x.fromId)} dan ${st.accountName(x.toId)} sudah kembali.'
        : 'Pindah saldo ini sudah tidak bisa dibatalkan.'),
  ));
}

/// Semua pindah saldo, terbaru dulu.
class TransfersScreen extends StatelessWidget {
  const TransfersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final groups = <DateTime, List<Transfer>>{};
    for (final x in st.transfers) {
      groups.putIfAbsent(dayOnly(x.at), () => []).add(x);
    }
    final days = groups.entries.toList();
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            const BackHeader('Riwayat pindah saldo'),
            const SizedBox(height: 14),
            if (st.accounts.length > 1)
              PrimaryButton('Pindah saldo', () => showTransferSheet(context)),
            if (st.transfersLocal && days.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                'Riwayat ini baru tersimpan di HP ini. Supaya ikut tersimpan di '
                'cloud, jalankan ulang supabase/schema.sql di Supabase.',
                style: T.body(13.5, color: C.peach),
              ),
            ],
            if (days.isEmpty) ...[
              const SizedBox(height: 14),
              const Bento(
                child: EmptyState(
                  Icons.swap_horiz_rounded,
                  'Belum ada pindah saldo',
                  'Pindah saldo antar rekening akan tercatat di sini dan bisa dibatalkan.',
                ),
              ),
            ],
            for (final e in days) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
                child: Text(dayHeading(e.key), style: T.label(13, color: C.text)),
              ),
              Bento(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Column(children: [for (final x in e.value) TransferTile(x)]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
