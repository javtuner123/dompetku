import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import 'audit_screen.dart' show MonthSwitcher;
import 'components.dart';

/// Pilih rentang tanggal: ketuk hari pertama, lalu hari terakhir.
Future<DateTimeRange?> pickRange(BuildContext context, DateTimeRange? now) =>
    showAppSheet<DateTimeRange>(context, (_) => _RangeSheet(now));

class _RangeSheet extends StatefulWidget {
  final DateTimeRange? now;
  const _RangeSheet(this.now);
  @override
  State<_RangeSheet> createState() => _RangeSheetState();
}

class _RangeSheetState extends State<_RangeSheet> {
  final today = dayOnly(DateTime.now());
  late DateTime? a = widget.now?.start;

  /// Bulan berjalan dipotong sampai hari ini.
  late DateTime? b = switch (widget.now?.end) {
    final e? when e.isAfter(today) => today,
    final e => e,
  };
  late DateTime month = monthStart(b ?? today);

  void _tap(DateTime d) => setState(() {
        if (a == null || b != null || d.isBefore(a!)) {
          a = d;
          b = null;
        } else {
          b = d;
        }
      });

  @override
  Widget build(BuildContext context) {
    final start = a, end = b ?? a;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Pilih rentang tanggal', style: T.display(19)),
      const SizedBox(height: 4),
      Text(
        start != null && b == null
            ? 'Sekarang ketuk hari terakhir. Untuk satu hari saja, langsung tampilkan.'
            : 'Ketuk hari pertama, lalu hari terakhir.',
        style: T.body(13.5, color: C.muted),
      ),
      const SizedBox(height: 10),
      MonthSwitcher(
        month: month,
        canNext: month.isBefore(monthStart(today)),
        onChange: (m) => setState(() => month = m),
      ),
      const SizedBox(height: 6),
      Row(children: [
        for (final d in const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'])
          Expanded(
            child: Text(d, textAlign: TextAlign.center, style: T.label(12)),
          ),
      ]),
      const SizedBox(height: 4),
      for (var w = 0; w < 6; w++) _week(w),
      const SizedBox(height: 14),
      PrimaryButton(
        start == null ? 'Pilih tanggal dulu' : 'Tampilkan ${rangeLabel(start, end!)}',
        start == null
            ? null
            : () => Navigator.pop(context, DateTimeRange(start: start, end: end!)),
      ),
    ]);
  }

  Widget _week(int w) {
    final first = 1 - (month.weekday - 1) + w * 7;
    if (first > daysInMonth(month)) return const SizedBox.shrink();
    return Row(children: [
      for (var i = 0; i < 7; i++)
        Expanded(
          child: first + i < 1 || first + i > daysInMonth(month)
              ? const SizedBox(height: 46)
              : _day(DateTime(month.year, month.month, first + i)),
        ),
    ]);
  }

  Widget _day(DateTime d) {
    final end = b ?? a;
    final edge = (a != null && sameDay(d, a!)) || (end != null && sameDay(d, end));
    final inside = a != null && !d.isBefore(a!) && !d.isAfter(end!);
    final future = d.isAfter(today);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 1),
      child: Semantics(
        button: !future,
        selected: inside,
        label: dayLabel(d),
        excludeSemantics: true,
        child: Material(
          color: edge
              ? C.accent
              : inside
                  ? C.surface2
                  : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: future ? null : () => _tap(d),
            child: SizedBox(
              height: 42,
              child: Center(
                child: Text(
                  '${d.day}',
                  style: T.body(15,
                      weight: inside ? FontWeight.w700 : FontWeight.w500,
                      color: edge
                          ? C.on
                          : future
                              ? C.faint
                              : C.text),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
