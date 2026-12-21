import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../services/insights.dart';
import '../state/app_state.dart';
import 'components.dart';
import 'add_sheet.dart';

/// Audit harian: kalender heatmap + rincian & vonis per hari.
class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key});
  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  DateTime month = monthStart(DateTime.now());
  DateTime selected = dayOnly(DateTime.now());
  bool showAllDays = false;

  static Color verdictColor(DayVerdict v) => switch (v) {
        DayVerdict.none => C.surface2,
        DayVerdict.hemat => C.mint,
        DayVerdict.aman => C.lavender,
        DayVerdict.boros => C.coral,
      };

  static String verdictText(DayVerdict v) => switch (v) {
        DayVerdict.none => 'Belum ada catatan',
        DayVerdict.hemat => 'Hemat',
        DayVerdict.aman => 'Aman',
        DayVerdict.boros => 'Boros',
      };

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final ins = st.insights;
    final days = ins.auditMonth(month);
    final sel = days.firstWhere((d) => sameDay(d.day, selected),
        orElse: () => days.first);
    final count = {
      for (final v in DayVerdict.values) v: days.where((d) => d.verdict == v).length
    };
    final isCurrent = sameDay(month, monthStart(DateTime.now()));

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 140),
      children: [
        Text('Audit Harian', style: T.display(30)),
        const SizedBox(height: 4),
        Text('Setiap hari dinilai terhadap batas harianmu.',
            style: T.body(13.5, color: C.muted)),
        const SizedBox(height: 18),
        _MonthSwitcher(
          month: month,
          canNext: !isCurrent,
          onChange: (m) => setState(() {
            month = m;
            selected = sameDay(m, monthStart(DateTime.now()))
                ? dayOnly(DateTime.now())
                : m;
          }),
        ),
        const SizedBox(height: 14),

        // Ringkasan vonis
        Row(children: [
          for (final v in [DayVerdict.hemat, DayVerdict.aman, DayVerdict.boros]) ...[
            Expanded(
              child: Bento(
                color: verdictColor(v).withValues(alpha: 0.13),
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
                radius: 22,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${count[v]}', style: T.display(28, color: verdictColor(v))),
                  Text(verdictText(v), style: T.label(12, color: C.text)),
                ]),
              ),
            ),
            if (v != DayVerdict.boros) const SizedBox(width: 10),
          ],
        ]),
        const SizedBox(height: 12),

        // Kalender heatmap
        Bento(
          child: Column(children: [
            Row(
              children: [
                for (final d in ['S', 'S', 'R', 'K', 'J', 'S', 'M'])
                  Expanded(
                      child: Center(child: Text(d, style: T.label(11.5)))),
              ],
            ),
            const SizedBox(height: 8),
            _grid(days),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final v in [DayVerdict.hemat, DayVerdict.aman, DayVerdict.boros]) ...[
                Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                        color: verdictColor(v), shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text(verdictText(v).split(' ').first, style: T.label(11.5)),
                const SizedBox(width: 14),
              ],
              Text('◆ anomali', style: T.label(11.5, color: C.peach)),
            ]),
          ]),
        ),

        // Saldo per hari: masuk, keluar, saldo akhir hari
        if (days.any((d) => d.balance != null)) ...[
          SectionTitle('Saldo per hari',
              action: showAllDays ? 'Ringkas' : 'Semua hari',
              onAction: () => setState(() => showAllDays = !showAllDays)),
          Bento(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(children: [
              for (final d in days.reversed
                  .where((d) => d.balance != null)
                  .take(showAllDays ? 31 : 7))
                _dayRow(d),
            ]),
          ),
        ],

        // Detail hari terpilih
        SectionTitle(dayLabel(sel.day)),
        Bento(
          gradient: LinearGradient(
            colors: [verdictColor(sel.verdict).withValues(alpha: 0.2), C.surface],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Pengeluaran', style: T.label(12)),
                  const SizedBox(height: 4),
                  Text(rp(sel.expense), style: T.display(28)),
                ]),
              ),
              Chip2(verdictText(sel.verdict),
                  bg: verdictColor(sel.verdict).withValues(alpha: 0.2),
                  fg: sel.verdict == DayVerdict.none ? C.muted : verdictColor(sel.verdict)),
            ]),
            if (sel.txns.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Chip2('${sel.txns.length} transaksi'),
                if (sel.income > 0) Chip2('+${rpShort(sel.income)} masuk', fg: C.mint),
                if (sel.topCategory != null)
                  Chip2('Terbesar: ${sel.topCategory!.name}',
                      icon: sel.topCategory!.icon),
              ]),
            ],
            if (sel.balance != null) ...[
              const SizedBox(height: 14),
              _limitLine(sel),
            ],
            if (sel.anomaly) ...[
              const SizedBox(height: 12),
              Text(
                  '◆ Hari ini lebih dari 2× pengeluaran harian biasanya. Pastikan memang kebutuhan, bukan impuls.',
                  style: T.body(13, color: C.peach)),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        Bento(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: sel.txns.isEmpty
              ? const EmptyState(Icons.event_busy_rounded, 'Kosong', 'Tidak ada transaksi di hari ini.')
              : Column(children: [
                  for (final t in sel.txns)
                    TxTile(t, onTap: () => showEditSheet(context, t)),
                ]),
        ),
      ],
    );
  }

  Widget _limitLine(DayAudit d) {
    Widget col(String label, String v, Color c) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: T.label(12)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(v, style: T.body(15, weight: FontWeight.w600, color: c)),
            ),
          ]),
        );
    return Row(children: [
      col('Saldo awal', rp(d.balance! - d.net), C.text),
      col('Masuk − keluar', '${d.net < 0 ? '-' : '+'}${rp(d.net.abs())}',
          d.net < 0 ? C.coral : C.mint),
      col('Saldo akhir', rp(d.balance!), d.balance! < 0 ? C.coral : C.lime),
    ]);
  }

  Widget _dayRow(DayAudit d) {
    final isSel = sameDay(d.day, selected);
    return InkWell(
      onTap: () => setState(() => selected = d.day),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          SizedBox(
            width: 62,
            child: Text(
              DateFormat('EEE d', 'id_ID').format(d.day),
              style: T.label(13, color: isSel ? C.lime : C.text),
            ),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (d.income > 0)
                Text('+${rp(d.income)}', style: T.body(13, color: C.mint)),
              if (d.expense > 0)
                Text('-${rp(d.expense)}', style: T.body(13, color: C.coral)),
              if (d.income == 0 && d.expense == 0)
                Text('Tidak ada transaksi', style: T.body(12.5, color: C.muted)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('Saldo', style: T.label(11)),
            Text(
              rp(d.balance!),
              style: T.body(14,
                  weight: FontWeight.w600,
                  color: d.balance! < 0 ? C.coral : C.text),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _grid(List<DayAudit> days) {
    final offset = days.first.day.weekday - 1; // Senin = 0
    final cells = <Widget>[
      for (var i = 0; i < offset; i++) const SizedBox(),
      for (final d in days) _cell(d),
    ];
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      children: cells,
    );
  }

  Widget _cell(DayAudit d) {
    final isSel = sameDay(d.day, selected);
    final future = d.day.isAfter(DateTime.now());
    final color = verdictColor(d.verdict);
    final filled = d.verdict != DayVerdict.none;
    return GestureDetector(
      onTap: future ? null : () => setState(() => selected = d.day),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: filled ? color.withValues(alpha: isSel ? 1 : 0.85) : C.surface2.withValues(alpha: future ? 0.4 : 1),
          borderRadius: BorderRadius.circular(12),
          border: isSel ? Border.all(color: Colors.white, width: 2) : null,
        ),
        child: Stack(children: [
          Center(
            child: Text('${d.day.day}',
                style: T.label(13,
                    color: filled ? Colors.black : (future ? C.faint : C.muted))),
          ),
          if (d.anomaly)
            const Positioned(
                right: 4,
                top: 2,
                child: Text('◆', style: TextStyle(fontSize: 8, color: Colors.black))),
        ]),
      ),
    );
  }
}

class _MonthSwitcher extends StatelessWidget {
  final DateTime month;
  final bool canNext;
  final ValueChanged<DateTime> onChange;
  const _MonthSwitcher(
      {required this.month, required this.canNext, required this.onChange});
  @override
  Widget build(BuildContext context) => Row(children: [
        _btn('‹', () => onChange(DateTime(month.year, month.month - 1))),
        Expanded(
            child: Center(child: Text(monthLabel(month), style: T.display(17)))),
        _btn('›', canNext ? () => onChange(DateTime(month.year, month.month + 1)) : null),
      ]);

  Widget _btn(String s, VoidCallback? onTap) => Pressable(
        onTap: onTap ?? () {},
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: onTap == null ? C.surface : C.surface2, shape: BoxShape.circle),
          child: Text(s,
              style: T.display(22, color: onTap == null ? C.faint : C.text)),
        ),
      );
}

class MonthSwitcher extends _MonthSwitcher {
  const MonthSwitcher(
      {required super.month, required super.canNext, required super.onChange});
}
