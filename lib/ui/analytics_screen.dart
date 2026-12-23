import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/insights.dart';
import '../state/app_state.dart';
import 'add_sheet.dart';
import 'audit_screen.dart' show MonthSwitcher;
import 'category_history.dart';
import 'components.dart';
import 'range_sheet.dart';

/// Analisis bulanan: tren 6 bulan, laju pengeluaran, & komposisi kategori.
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});
  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  DateTime month = monthStart(DateTime.now());
  int touchedPie = -1;

  /// Hari yang dilihat di "Ke mana uangnya?"; null = sebulan penuh.
  DateTimeRange? range;
  TxnFilter filter = const TxnFilter(); // penyaring riwayat transaksi

  void _setMonth(DateTime m) => setState(() {
        month = m;
        range = null;
        touchedPie = -1;
      });

  void _openHistory(TxnFilter f) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => CategoryHistoryScreen(f)));

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final ins = st.insights;
    final months = ins.lastMonths(6);
    final mTx = ins.inMonth(month);
    final inc = Insights.sumOf(mTx, TxType.income);
    final exp = Insights.sumOf(mTx, TxType.expense);
    final rate = inc == 0 ? 0.0 : (inc - exp) / inc;
    final isCurrent = sameDay(month, monthStart(DateTime.now()));

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Text('Analisis', style: T.display(26)),
        const SizedBox(height: 4),
        Text('Ke mana uangmu pergi tiap bulan.',
            style: T.body(13.5, color: C.muted)),
        const SizedBox(height: 18),
        MonthSwitcher(
            month: month,
            canNext: !isCurrent,
            onChange: _setMonth),
        const SizedBox(height: 14),

        Bento(
          child: Row(children: [
            Expanded(child: _kpi('Masuk', rp(inc), C.mint)),
            const SizedBox(width: 14),
            Expanded(child: _kpi('Keluar', rp(exp), C.coral)),
            const SizedBox(width: 14),
            Expanded(
                child: _kpi('Ditabung', inc == 0 ? 'Belum ada' : pct(rate),
                    rate >= 0 ? C.text : C.coral)),
          ]),
        ),
        if (Insights.loanNote(mTx) case final note?)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
            child: Text(note, style: T.body(13, color: C.muted)),
          ),

        // 1. Tren 6 bulan
        const SectionTitle('Tren 6 bulan'),
        Bento(
          padding: const EdgeInsets.fromLTRB(12, 22, 16, 12),
          child: Column(children: [
            SizedBox(height: 210, child: _barChart(months)),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _legend(C.mint, 'Pemasukan'),
              const SizedBox(width: 18),
              _legend(C.coral, 'Pengeluaran'),
            ]),
          ]),
        ),

        // 2. Pemasukan vs pengeluaran kumulatif
        const SectionTitle('Laju pemasukan vs pengeluaran'),
        Bento(
          padding: const EdgeInsets.fromLTRB(12, 18, 18, 12),
          child: Column(children: [
            _gapHeader(ins),
            const SizedBox(height: 14),
            SizedBox(height: 210, child: _lineChart(ins)),
            const SizedBox(height: 10),
            Wrap(alignment: WrapAlignment.center, spacing: 16, runSpacing: 6, children: [
              _legend(C.mint, 'Pemasukan'),
              _legend(C.coral, 'Pengeluaran'),
              if (st.settings.monthlyBudget > 0) _legend(C.muted, 'Jalur budget'),
            ]),
          ]),
        ),

        // 3. Komposisi kategori
        ..._whereItWent(st),

        // 4. Riwayat per kategori
        ..._history(st),
      ],
    );
  }

  List<Widget> _whereItWent(AppState st) {
    final today = dayOnly(DateTime.now());
    final days = range ??
        DateTimeRange(start: month, end: DateTime(month.year, month.month + 1, 0));
    final tx = TxnFilter(category: allSpending, range: days).apply(st.txns);
    final slices =
        range == null ? st.insights.categoryBreakdown(month) : Insights.breakdownOf(tx);
    final spent = Insights.sumOf(tx, TxType.expense);
    final day = DateTimeRange(start: today, end: today);
    final week = DateTimeRange(
        start: DateTime(today.year, today.month, today.day - 6), end: today);
    final custom = range != null && range != day && range != week;
    void pick(DateTimeRange? r) => setState(() {
          range = r;
          touchedPie = -1;
        });
    Widget chip(String label, bool on, VoidCallback tap) =>
        ChoiceChip(label: Text(label), selected: on, onSelected: (_) => tap());
    return [
      const SectionTitle('Ke mana uangnya?'),
      Wrap(spacing: 8, runSpacing: 4, children: [
        chip(monthLabel(month), range == null, () => pick(null)),
        chip('Hari ini', range == day, () => pick(day)),
        chip('7 hari terakhir', range == week, () => pick(week)),
        chip(custom ? rangeLabel(days.start, days.end) : 'Pilih rentang', custom, () async {
          final r = await pickRange(context, days);
          if (r != null && mounted) pick(r);
        }),
      ]),
      const SizedBox(height: 10),
    Bento(
      child: slices.isEmpty
          ? const EmptyState(Icons.donut_large_rounded, 'Belum ada pengeluaran', 'Tidak ada yang tercatat di hari itu.')
          : Column(children: [
              SizedBox(
                height: 200,
                child: Stack(alignment: Alignment.center, children: [
                  PieChart(PieChartData(
                    sectionsSpace: 3,
                    centerSpaceRadius: 62,
                    pieTouchData: PieTouchData(
                      touchCallback: (e, r) => setState(() => touchedPie =
                          (e.isInterestedForInteractions && r?.touchedSection != null)
                              ? r!.touchedSection!.touchedSectionIndex
                              : -1),
                    ),
                    sections: [
                      for (var i = 0; i < slices.length; i++)
                        PieChartSectionData(
                          value: slices[i].amount.toDouble(),
                          color: slices[i].cat.color,
                          radius: i == touchedPie ? 34 : 26,
                          showTitle: false,
                          cornerRadius: 6,
                        ),
                    ],
                  )),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    if (touchedPie >= 0 && touchedPie < slices.length)
                      Icon(slices[touchedPie].cat.icon,
                          size: 24, color: slices[touchedPie].cat.color)
                    else
                      Text('Total', style: T.label(12)),
                    Text(
                        rpShort(touchedPie >= 0 && touchedPie < slices.length
                            ? slices[touchedPie].amount
                            : spent),
                        style: T.display(20)),
                  ]),
                ]),
              ),
              const SizedBox(height: 16),
              for (final s in slices) _catRow(s, days),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => _openHistory(TxnFilter(category: allSpending, range: days)),
                child: const Text('Lihat semua transaksinya'),
              ),
            ]),
    ),
      if (range != null)
        if (Insights.loanNote(tx) case final note?)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
            child: Text(note, style: T.body(13, color: C.muted)),
          ),
    ];
  }

  /// Semua transaksi dari bulan apa pun, dengan penyaringnya.
  List<Widget> _history(AppState st) {
    final list = filter.apply(st.txns);
    return [
      const SectionTitle('Riwayat transaksi'),
      Text('Dari semua bulan. Saring sesuai yang mau kamu cari.',
          style: T.body(13.5, color: C.muted)),
      const SizedBox(height: 10),
      TxnFilterFields(value: filter, onChanged: (f) => setState(() => filter = f)),
      const SizedBox(height: 10),
      Bento(
        child: list.isEmpty
            ? const EmptyState(Icons.receipt_long_rounded, 'Tidak ada transaksi',
                'Coba ganti salah satu filternya.')
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(sumLine(list), style: T.body(15, weight: FontWeight.w600)),
                const SizedBox(height: 6),
                for (final t in list.take(5))
                  TxTile(t, showDate: true, onTap: () => showEditSheet(context, t)),
                if (list.length > 5)
                  Center(
                    child: TextButton(
                      onPressed: () => _openHistory(filter),
                      child: Text('Lihat semua ${list.length} transaksi'),
                    ),
                  ),
              ]),
      ),
    ];
  }

  Widget _kpi(String label, String value, Color color) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: T.label(12.5))),
        const SizedBox(height: 4),
        FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: T.display(17, color: color))),
      ]);

  Widget _legend(Color c, String s) => Row(children: [
        Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(s, style: T.label(12)),
      ]);

  /// Ketuk untuk melihat transaksinya di hari-hari itu.
  Widget _catRow(CatSlice s, DateTimeRange days) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openHistory(TxnFilter(category: s.cat.key, range: days)),
        child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          EmojiBadge(s.cat, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(s.cat.name, style: T.body(14, weight: FontWeight.w600))),
                Text(rpShort(s.amount), style: T.display(14.5, weight: FontWeight.w600)),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: LinearProgressIndicator(
                      value: s.share,
                      minHeight: 6,
                      color: s.cat.color,
                      backgroundColor: C.surface2,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 104,
                  child: Text(
                    s.changeVsLastMonth == null
                        ? pct(s.share)
                        : '${pct(s.share)}, ${s.changeVsLastMonth! >= 0 ? 'naik' : 'turun'} ${pct(s.changeVsLastMonth!.abs())}',
                    textAlign: TextAlign.right,
                    style: T.label(11,
                        color: s.changeVsLastMonth == null
                            ? C.muted
                            : (s.changeVsLastMonth! > 0 ? C.coral : C.mint)),
                  ),
                ),
              ]),
            ]),
          ),
        ]),
      ),
      );

  Widget _barChart(List<MonthTotals> months) {
    final maxY = months.fold<int>(0, (a, m) => max(a, max(m.income, m.expense)));
    final top = maxY == 0 ? 1000000.0 : maxY * 1.18;
    return BarChart(BarChartData(
      maxY: top,
      alignment: BarChartAlignment.spaceAround,
      borderData: FlBorderData(show: false),
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        horizontalInterval: top / 4,
        getDrawingHorizontalLine: (_) =>
            FlLine(color: C.stroke, strokeWidth: 1, dashArray: [4, 4]),
      ),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 44,
            interval: top / 4,
            getTitlesWidget: (v, meta) => SideTitleWidget(
              meta: meta,
              child: Text(rpAxis(v).replaceFirst('Rp ', ''), style: T.label(10, color: C.faint)),
            ),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            getTitlesWidget: (v, meta) {
              final m = months[v.toInt()].month;
              final sel = sameDay(m, month);
              return SideTitleWidget(
                meta: meta,
                child: Text(monthShort(m),
                    style: T.label(11.5, color: sel ? C.accent : C.muted)),
              );
            },
          ),
        ),
      ),
      barTouchData: BarTouchData(
        touchCallback: (e, r) {
          if (e is FlTapUpEvent && r?.spot != null) {
            _setMonth(months[r!.spot!.touchedBarGroupIndex].month);
          }
        },
        touchTooltipData: BarTouchTooltipData(
          getTooltipColor: (_) => C.surface2,
          tooltipBorderRadius: BorderRadius.circular(12),
          getTooltipItem: (g, gi, rod, ri) => BarTooltipItem(
            rpShort(rod.toY),
            T.label(12, color: rod.color ?? C.text),
          ),
        ),
      ),
      barGroups: [
        for (var i = 0; i < months.length; i++)
          BarChartGroupData(x: i, barsSpace: 5, barRods: [
            _rod(months[i].income, C.mint, sameDay(months[i].month, month), top),
            _rod(months[i].expense, C.coral, sameDay(months[i].month, month), top),
          ]),
      ],
    ));
  }

  BarChartRodData _rod(int v, Color c, bool sel, double top) => BarChartRodData(
        toY: v.toDouble(),
        width: 12,
        color: sel ? c : c.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(6),
        backDrawRodData: BackgroundBarChartRodData(
            show: true, toY: top, color: C.text.withValues(alpha: 0.04)),
      );

  /// Selisih pemasukan - pengeluaran s.d. hari ini (atau akhir bulan).
  Widget _gapHeader(Insights ins) {
    final inc = ins.cumulativeDaily(month, type: TxType.income);
    final exp = ins.cumulativeDaily(month);
    final isCurrent = sameDay(month, monthStart(DateTime.now()));
    final i = (isCurrent ? DateTime.now().day : inc.length) - 1;
    final gap = inc[i] - exp[i];
    final ratio = inc[i] == 0 ? null : exp[i] / inc[i];
    final color = gap >= 0 ? C.mint : C.coral;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(isCurrent ? 'Selisih s.d. hari ini' : 'Selisih akhir bulan',
                  style: T.label(12)),
              const SizedBox(height: 4),
              FittedBox(
                child: Text('${gap >= 0 ? '+' : '−'}${rp(gap.abs())}',
                    style: T.display(24, color: color)),
              ),
            ]),
            if (ratio != null)
              Chip2(
                ratio <= 1
                    ? '${pct(ratio)} pemasukan terpakai'
                    : 'Lebih ${pct(ratio - 1)} dari pemasukan',
                bg: color.withValues(alpha: 0.15),
                fg: color,
              ),
          ],
        ),
      ),
    );
  }

  Widget _lineChart(Insights ins) {
    final exp = ins.cumulativeDaily(month);
    final inc = ins.cumulativeDaily(month, type: TxType.income);
    final n = exp.length;
    final isCurrent = sameDay(month, monthStart(DateTime.now()));
    final upto = isCurrent ? DateTime.now().day : n;
    final budget = ins.s.monthlyBudget.toDouble();
    final maxY = [
          budget,
          exp.isEmpty ? 0.0 : exp[upto - 1].toDouble(),
          inc.isEmpty ? 0.0 : inc[upto - 1].toDouble(),
        ].reduce(max) *
        1.12;
    final top = maxY == 0 ? 1000000.0 : maxY;

    List<FlSpot> spots(List<int> v) =>
        [for (var d = 1; d <= upto; d++) FlSpot(d.toDouble(), v[d - 1].toDouble())];

    LineChartBarData line(List<int> v, Color c) => LineChartBarData(
          spots: spots(v),
          isCurved: true,
          curveSmoothness: 0.2,
          preventCurveOverShooting: true,
          color: c,
          barWidth: 3,
          isStrokeCapRound: true,
          dotData: FlDotData(
            show: true,
            checkToShowDot: (s, _) => s.x == upto,
            getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                radius: 4.5, color: c, strokeWidth: 2.5, strokeColor: C.surface),
          ),
        );

    return LineChart(LineChartData(
      minX: 1,
      maxX: n.toDouble(),
      minY: 0,
      maxY: top,
      borderData: FlBorderData(show: false),
      gridData: FlGridData(
        drawVerticalLine: false,
        horizontalInterval: top / 4,
        getDrawingHorizontalLine: (_) =>
            FlLine(color: C.stroke, strokeWidth: 1, dashArray: [4, 4]),
      ),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 44,
            interval: top / 4,
            getTitlesWidget: (v, meta) => SideTitleWidget(
              meta: meta,
              child: Text(rpAxis(v).replaceFirst('Rp ', ''), style: T.label(10, color: C.faint)),
            ),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            interval: 7,
            getTitlesWidget: (v, meta) => SideTitleWidget(
              meta: meta,
              child: Text('${v.toInt()}', style: T.label(11, color: C.faint)),
            ),
          ),
        ),
      ),
      // Area di antara dua garis = selisih (gap) pemasukan & pengeluaran.
      betweenBarsData: [
        BetweenBarsData(
          fromIndex: 0,
          toIndex: 1,
          color: C.mint.withValues(alpha: 0.10),
        ),
      ],
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => C.surface2,
          fitInsideHorizontally: true,
          getTooltipItems: (touched) => [
            for (final s in touched)
              switch (s.barIndex) {
                0 => LineTooltipItem('Tgl ${s.x.toInt()}\nMasuk ${rpShort(s.y)}',
                    T.label(12, color: C.mint)),
                1 => LineTooltipItem('Keluar ${rpShort(s.y)}',
                    T.label(12, color: C.coral)),
                _ => LineTooltipItem('Budget ${rpShort(s.y)}',
                    T.label(12, color: C.muted)),
              },
          ],
        ),
      ),
      lineBarsData: [
        line(inc, C.mint), // index 0
        line(exp, C.coral), // index 1
        if (budget > 0)
          LineChartBarData(
            spots: [const FlSpot(1, 0), FlSpot(n.toDouble(), budget)],
            color: C.muted,
            barWidth: 1.5,
            dashArray: [6, 6],
            dotData: const FlDotData(show: false),
          ),
      ],
    ));
  }
}

