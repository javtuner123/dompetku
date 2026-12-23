import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/history_search.dart';
import '../services/insights.dart';
import '../state/app_state.dart';
import 'add_sheet.dart';
import 'audit_screen.dart' show MonthSwitcher;
import 'components.dart';
import 'search_screen.dart';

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
    final total = Insights.sumOf(list, widget.type);
    final loanNote = Insights.loanNote(list);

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
            BackHeader(isIncome ? 'Pemasukan' : 'Pengeluaran'),
            const SizedBox(height: 10),
            SearchBox(kind: isIncome ? SearchKind.income : SearchKind.expense),
            const SizedBox(height: 10),
            MonthSwitcher(
              month: month,
              canNext: !sameDay(month, monthStart(DateTime.now())),
              onChange: (m) => setState(() => month = m),
            ),
            const SizedBox(height: 14),
            Bento(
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
            if (loanNote != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
                child: Text(loanNote, style: T.body(13, color: C.muted)),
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
                  if (Insights.sumOf(e.value, widget.type) case final sum when sum > 0)
                    Text(rp(sum), style: T.label(13, color: color)),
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
}
