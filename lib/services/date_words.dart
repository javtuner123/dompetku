/// Mengenali sebutan hari di kalimat: "kemarin", "dua hari lalu",
/// "tanggal 5", "hari Senin", "3 Desember". Offline, tanpa AI.
///
/// Hanya tanggal yang sudah lewat; "besok" atau "minggu depan" diabaikan.
class DateWords {
  static const _days = {
    'senin': 1, 'selasa': 2, 'rabu': 3, 'kamis': 4,
    'jumat': 5, 'sabtu': 6, 'minggu': 7, 'ahad': 7,
  };
  static const _months = {
    'januari': 1, 'februari': 2, 'pebruari': 2, 'maret': 3, 'april': 4,
    'mei': 5, 'juni': 6, 'juli': 7, 'agustus': 8, 'september': 9,
    'oktober': 10, 'november': 11, 'nopember': 11, 'desember': 12,
  };
  static const _part = r'(?:\s+(?:pagi|siang|sore|malam|malem))?';
  static const _ago = r'(?:yang\s+|yg\s+)?(?:lalu|kemarin|kemaren|silam)';
  static final _dayNames = _days.keys.join('|');
  static final _monthNames = _months.keys.join('|');

  static final _rules = <(RegExp, DateTime? Function(Match, DateTime))>[
    // "tanggal 5", "tanggal 5 desember 2026", "tgl 28 bulan lalu"
    (
      RegExp('\\b(?:tanggal|tgl)\\s+(\\d{1,2})(?!\\d|[.,]\\d|\\s*(?:ribu|rb|k|juta|jt)\\b)'
          '(?:\\s+(?:bulan\\s+)?($_monthNames)(?:\\s+(20\\d\\d))?|\\s+(bulan\\s+(?:lalu|kemarin|kemaren)))?'),
      (m, now) => _date(int.parse(m[1]!), m[2], m[3], m[4] != null, now),
    ),
    // "5 desember"
    (
      RegExp('\\b(\\d{1,2})\\s+($_monthNames)(?:\\s+(20\\d\\d))?\\b'),
      (m, now) => _date(int.parse(m[1]!), m[2], m[3], false, now),
    ),
    (
      RegExp(r'\b(?:kemarin|kemaren)\s+(?:lusa|dulu)\b'),
      (_, now) => _back(now, 2),
    ),
    (
      RegExp('\\b(\\d{1,2}|se)\\s*(hari|minggu|pekan|bulan)\\s+$_ago\\b'),
      (m, now) {
        final n = m[1] == 'se' ? 1 : int.parse(m[1]!);
        if (m[2] != 'bulan') return _back(now, m[2] == 'hari' ? n : n * 7);
        final last = DateTime(now.year, now.month - n + 1, 0).day;
        return DateTime(now.year, now.month - n, now.day < last ? now.day : last);
      },
    ),
    // "hari senin", "hari senin kemarin", "senin lalu"
    (
      RegExp('\\bhari\\s+($_dayNames)\\b(?!\\s+(?:depan|besok|nanti))(\\s+$_ago)?$_part'),
      (m, now) => _weekday(m[1]!, m[2] != null, now),
    ),
    (
      RegExp('\\b(senin|selasa|rabu|kamis|jumat|sabtu)\\s+$_ago\\b$_part'),
      (m, now) => _weekday(m[1]!, true, now),
    ),
    (RegExp('\\b(?:minggu|pekan)\\s+$_ago\\b'), (_, now) => _back(now, 7)),
    (
      RegExp(r'\b(?:semalam|semalem|tadi\s+mal[ae]m|mal[ae]m\s+tadi)\b'),
      (_, now) => _back(now, 1),
    ),
    (RegExp('\\b(?:kemarin|kemaren|kmrn)\\b$_part'), (_, now) => _back(now, 1)),
    (
      RegExp(r'\b(?:hari\s+ini|tadi(?:\s+(?:pagi|siang|sore))?|barusan|baru\s+saja|baru\s+aja)\b'),
      (_, now) => _back(now, 0),
    ),
  ];

  static ({DateTime date, int start, int end})? find(String text, DateTime now) {
    final lower = text.toLowerCase().replaceAll("jum'at", 'jumat ');
    for (final (re, fn) in _rules) {
      final m = re.firstMatch(lower);
      if (m == null) continue;
      final d = fn(m, now);
      if (d != null) return (date: d, start: m.start, end: m.end);
    }
    return null;
  }

  static DateTime _back(DateTime now, int days) =>
      DateTime(now.year, now.month, now.day - days);

  static DateTime _weekday(String name, bool past, DateTime now) {
    var back = (now.weekday - _days[name]!) % 7;
    if (back == 0 && past) back = 7;
    return _back(now, back);
  }

  /// Tanggal tanpa bulan/tahun = yang terakhir lewat.
  static DateTime? _date(
      int day, String? month, String? year, bool lastMonth, DateTime now) {
    if (day < 1 || day > 31) return null;
    final today = _back(now, 0);
    DateTime? valid(int y, int m) {
      final d = DateTime(y, m, day);
      return d.day == day ? d : null;
    }

    if (month != null) {
      final m = _months[month]!;
      final d = valid(year == null ? now.year : int.parse(year), m);
      if (d == null || !d.isAfter(today)) return d;
      return year == null ? valid(now.year - 1, m) : null;
    }
    if (lastMonth) return valid(now.year, now.month - 1);
    for (var back = 0; back < 3; back++) {
      final d = valid(now.year, now.month - back);
      if (d != null && !d.isAfter(today)) return d;
    }
    return null;
  }
}
