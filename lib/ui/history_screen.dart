import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'add_sheet.dart';
import 'audit_screen.dart' show MonthSwitcher;
import 'components.dart';

/// Riwayat khusus pemasukan ATAU pengeluaran (hanya untuk melihat & mengubah).
class HistoryScreen extends StatefulWidget {
  final TxType type;
  const HistoryScreen({super.key, required this.type});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime month = monthStart(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final isIncome = widget.type == TxType.income;
    final color = isIncome ? C.mint : C.coral;
    final list = st.insights
        .inMonth(month)
        .where((t) => t.type == widget.type)
        .toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    final total = list.fold<int>(0, (a, t) => a + t.amount);

    // Kelompokkan per hari
    final groups = <DateTime, List<Txn>>{};
    for (final t in list) {
      groups.putIfAbsent(dayOnly(t.occurredAt), () => []).add(t);
    }

    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            Row(children: [
              _circleBtn('‹', () => Navigator.pop(context)),
              const SizedBox(width: 14),
              Text(isIncome ? 'Riwayat Pemasukan' : 'Riwayat Pengeluaran',
                  style: T.display(24)),
            ]),
            const SizedBox(height: 18),
            MonthSwitcher(
              month: month,
              canNext: !sameDay(month, monthStart(DateTime.now())),
              onChange: (m) => setState(() => month = m),
            ),
            const SizedBox(height: 14),
            Bento(
              gradient: LinearGradient(
                colors: [color.withValues(alpha: 0.22), C.surface],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Total ${monthLabel(month)}', style: T.label(12.5)),
                    const SizedBox(height: 6),
                    FittedBox(child: Text(rp(total), style: T.display(30, color: color))),
                  ]),
                ),
                Chip2('${list.length} transaksi'),
              ]),
            ),
            if (list.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
                child: Text('Ketuk transaksi untuk mengubah atau menghapus.',
                    style: T.label(12, color: C.faint)),
              ),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Bento(
                  child: EmptyState(isIncome ? Icons.work_rounded : Icons.receipt_long_rounded, 'Belum ada catatan',
                      'Tambahkan lewat tombol + di beranda atau shortcut.'),
                ),
              ),
            for (final e in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
                child: Row(children: [
                  Expanded(child: Text(dayLabel(e.key), style: T.label(13, color: C.text))),
                  Text(rp(e.value.fold<int>(0, (a, t) => a + t.amount)),
                      style: T.label(13, color: color)),
                ]),
              ),
              Bento(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Column(children: [
                  for (final t in e.value)
                    TxTile(t, onTap: () => showEditSheet(context, t)),
                ]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _circleBtn(String s, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: C.surface2, shape: BoxShape.circle),
          child: Text(s, style: T.display(24)),
        ),
      );
}
