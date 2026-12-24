import 'package:intl/intl.dart';

final _full = NumberFormat.decimalPattern('id_ID');

/// Rp 1.250.000
String rp(num v) => '${v < 0 ? '-' : ''}Rp ${_full.format(v.abs().round())}';

/// Nominal untuk tampilan: selalu angka lengkap (Rp 1.250.000), tidak dibulatkan.
String rpShort(num v) => rp(v);

/// Ringkas, hanya untuk label sumbu grafik: Rp 1,2jt · Rp 45rb · Rp 900
String rpAxis(num v) {
  final a = v.abs();
  final sign = v < 0 ? '-' : '';
  String trim(double x) {
    final s = x.toStringAsFixed(x >= 100 ? 0 : 1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s.replaceAll('.', ',');
  }

  if (a >= 1e9) return '${sign}Rp ${trim(a / 1e9)}M';
  if (a >= 1e6) return '${sign}Rp ${trim(a / 1e6)}jt';
  if (a >= 1e3) return '${sign}Rp ${trim(a / 1e3)}rb';
  return '${sign}Rp ${a.round()}';
}

/// Banyaknya sesuatu, dengan titik ribuan.
String countLabel(int n) => _full.format(n);

String pct(double v) => '${(v * 100).round()}%';

String dayLabel(DateTime d) => DateFormat('EEEE, d MMM', 'id_ID').format(d);
String monthLabel(DateTime d) => DateFormat('MMMM yyyy', 'id_ID').format(d);
/// "23 Des 2026", "20–23 Des 2026", atau "28 Nov – 3 Des 2026".
String rangeLabel(DateTime a, DateTime b) {
  String f(String p, DateTime d) => DateFormat(p, 'id_ID').format(d);
  final end = f('d MMM yyyy', b);
  if (sameDay(a, b)) return end;
  if (a.year != b.year) return '${f('d MMM yyyy', a)} – $end';
  if (a.month != b.month) return '${f('d MMM', a)} – $end';
  return '${a.day}–$end';
}

String fullDate(DateTime d) => DateFormat('d MMMM yyyy', 'id_ID').format(d);
String monthShort(DateTime d) => DateFormat('MMM', 'id_ID').format(d);
String timeLabel(DateTime d) => DateFormat('HH:mm', 'id_ID').format(d);

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime monthStart(DateTime d) => DateTime(d.year, d.month);
DateTime nextMonth(DateTime d) => DateTime(d.year, d.month + 1);
int daysInMonth(DateTime d) => DateTime(d.year, d.month + 1, 0).day;
bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
