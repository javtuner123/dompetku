import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/holidays_fallback.dart';

/// Satu hari libur.
class Holiday {
  final String name;
  final bool cutiBersama;
  const Holiday(this.name, this.cutiBersama);
}

/// Daftar libur nasional Indonesia, diambil otomatis dari kalender publik
/// Google (diperbarui Google tiap tahun setelah SKB terbit). Disimpan di HP
/// agar tetap jalan offline; cadangan bawaan dipakai bila belum pernah
/// berhasil diunduh. Tidak ada data pengguna yang dikirim.
class HolidayService {
  static const url = 'https://calendar.google.com/calendar/ical/'
      'id.indonesian%23holiday%40group.v.calendar.google.com/public/basic.ics';
  static const _kData = 'holidays_v1';
  static const _kAt = 'holidays_at';
  static const maxAge = Duration(days: 7);

  static String key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}'
      '${d.day.toString().padLeft(2, '0')}';

  /// Libur nasional dari file ICS. "Perayaan" (bukan hari libur) diabaikan.
  static Map<String, Holiday> parseIcs(String ics) {
    final text = ics.replaceAll('\r\n', '\n').replaceAll('\n ', '');
    final out = <String, Holiday>{};
    for (final m in RegExp(r'BEGIN:VEVENT(.*?)END:VEVENT', dotAll: true).allMatches(text)) {
      final ev = m.group(1)!;
      String get(String k) =>
          RegExp('^$k[^:\\n]*:(.*)\$', multiLine: true).firstMatch(ev)?.group(1)?.trim() ?? '';
      if (!get('DESCRIPTION').toLowerCase().startsWith('hari libur nasional')) continue;
      final name = get('SUMMARY').replaceAll(r'\,', ',');
      final start = _date(get('DTSTART'));
      if (start == null) continue;
      final end = _date(get('DTEND')) ?? DateTime(start.year, start.month, start.day + 1);
      final lower = name.toLowerCase();
      final cuti = lower.contains('cuti bersama') || lower.contains('joint holiday');
      for (var i = 0; i < 14; i++) {
        final d = DateTime(start.year, start.month, start.day + i);
        if (!d.isBefore(end)) break;
        final k = key(d);
        // Libur resmi menang atas cuti bersama di hari yang sama.
        if (!out.containsKey(k) || out[k]!.cutiBersama) out[k] = Holiday(name, cuti);
      }
    }
    return out;
  }

  static DateTime? _date(String v) {
    if (v.length < 8) return null;
    final y = int.tryParse(v.substring(0, 4)),
        m = int.tryParse(v.substring(4, 6)),
        d = int.tryParse(v.substring(6, 8));
    return y == null || m == null || d == null ? null : DateTime(y, m, d);
  }

  /// Cadangan bawaan + data unduhan (unduhan menang untuk tahun yang dimilikinya).
  static Future<Map<String, Holiday>> load() async {
    final out = <String, Holiday>{
      for (final e in holidaysFallback.entries) e.key: Holiday(e.value.$2, e.value.$1 == 'c'),
    };
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_kData);
      if (raw != null) {
        final m = (jsonDecode(raw) as Map).cast<String, dynamic>();
        final years = m.keys.map((k) => k.substring(0, 4)).toSet();
        out.removeWhere((k, _) => years.contains(k.substring(0, 4)));
        m.forEach((k, v) {
          if (v is List && v.length == 2) out[k] = Holiday('${v[1]}', v[0] == 'c');
        });
      }
    } catch (_) {}
    return out;
  }

  /// Unduh ulang bila data lebih tua dari [maxAge]. Gagal = diam saja.
  static Future<bool> refreshIfStale({bool force = false}) async {
    try {
      final p = await SharedPreferences.getInstance();
      final at = p.getInt(_kAt) ?? 0;
      final age = DateTime.now().millisecondsSinceEpoch - at;
      if (!force && age < maxAge.inMilliseconds) return false;
      final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200 || res.bodyBytes.length > 2 * 1024 * 1024) return false;
      final days = parseIcs(utf8.decode(res.bodyBytes, allowMalformed: true));
      if (days.length < 10) return false; // isi aneh -> pakai data lama
      final y = DateTime.now().year;
      final keep = {
        for (final e in days.entries)
          if ((int.tryParse(e.key.substring(0, 4)) ?? 0) >= y - 1)
            e.key: [e.value.cutiBersama ? 'c' : 'n', e.value.name],
      };
      await p.setString(_kData, jsonEncode(keep));
      await p.setInt(_kAt, DateTime.now().millisecondsSinceEpoch);
      return true;
    } catch (_) {
      return false;
    }
  }
}
