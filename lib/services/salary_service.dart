import 'dart:math';

import 'package:uuid/uuid.dart';

import '../data/db.dart';
import '../data/models.dart';
import '../data/settings_store.dart';
import 'holiday_service.dart';
import 'notification_service.dart';

/// Tanggal merah menurut data libur; cuti bersama hanya bila dipilih.
IsHoliday holidayCheck(Map<String, Holiday> h, {required bool cutiBersama}) => (d) {
      final x = h[HolidayService.key(d)];
      return x != null && (cutiBersama || !x.cutiBersama);
    };

/// Aturan bila tanggal gajian jatuh di hari libur.
enum PaydayRule {
  /// Tanggal persis, apa pun harinya (libur tidak berpengaruh).
  exact('exact', 'Tanggal persis', 'Dicatat di tanggal itu, apa pun harinya'),

  /// Kantor libur Sabtu & Minggu -> mundur ke hari kerja sebelumnya.
  friday(
    'fri',
    'Libur Sabtu & Minggu',
    'Sabtu, Minggu, atau tanggal merah → dimajukan ke hari kerja sebelumnya',
  ),

  /// Kantor libur Minggu saja -> mundur ke hari kerja sebelumnya.
  saturday(
    'sat',
    'Libur Minggu saja',
    'Minggu atau tanggal merah → dimajukan ke hari kerja sebelumnya (Sabtu masuk)',
  );

  final String id;
  final String label;
  final String hint;
  const PaydayRule(this.id, this.label, this.hint);

  static PaydayRule of(String id) =>
      values.firstWhere((r) => r.id == id, orElse: () => PaydayRule.exact);
}

typedef IsHoliday = bool Function(DateTime day);
bool _noHoliday(DateTime _) => false;

/// Logika murni (mudah dites).
class Payday {
  /// Tanggal gajian "di atas kertas": tanggal 31 di bulan pendek -> tanggal
  /// terakhir bulan itu.
  static DateTime nominal(int year, int month, int day) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, min(max(day, 1), last));
  }

  /// Tanggal gajian sebenarnya untuk gaji bulan [year]-[month]: bila jatuh di
  /// hari libur kantor ([rule]) atau tanggal merah ([isHoliday]), mundur ke
  /// hari kerja sebelumnya. Bisa mundur ke bulan sebelumnya.
  static DateTime dateFor(int year, int month, int day, PaydayRule rule,
      {IsHoliday isHoliday = _noHoliday}) {
    var d = nominal(year, month, day);
    if (rule == PaydayRule.exact) return d;
    bool off(DateTime x) =>
        x.weekday == DateTime.sunday ||
        (rule == PaydayRule.friday && x.weekday == DateTime.saturday) ||
        isHoliday(x);
    for (var i = 0; i < 21 && off(d); i++) {
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return d;
  }

  static String monthKey(DateTime m) =>
      '${m.year.toString().padLeft(4, '0')}-${m.month.toString().padLeft(2, '0')}';

  static String dayKey(DateTime d) =>
      '${monthKey(d)}-${d.day.toString().padLeft(2, '0')}';

  /// Bulan-bulan gaji yang sudah jatuh tempo & belum dicatat, urut lama -> baru.
  ///
  /// - Hanya gajian yang tanggal aslinya SETELAH [start] (hari fitur dinyalakan).
  ///   Pakai tanggal asli, supaya data libur yang baru terunduh tidak membuat
  ///   satu bulan terlewat.
  /// - Hanya bulan setelah [last] (bulan terakhir yang sudah dicatat).
  /// - Paling jauh 3 bulan ke belakang (kalau HP lama mati).
  static List<(String key, DateTime date)> due({
    required DateTime today,
    required int day,
    required PaydayRule rule,
    required String start,
    required String last,
    IsHoliday isHoliday = _noHoliday,
  }) {
    final startDay = DateTime.tryParse(start);
    if (startDay == null) return const [];
    final t = DateTime(today.year, today.month, today.day);
    final out = <(String, DateTime)>[];
    // Gaji bulan depan bisa jatuh di akhir bulan ini (mis. tgl 1 hari Minggu).
    for (var i = -3; i <= 1; i++) {
      final m = DateTime(t.year, t.month + i);
      final key = monthKey(m);
      if (last.isNotEmpty && key.compareTo(last) <= 0) continue;
      if (!nominal(m.year, m.month, day).isAfter(startDay)) continue;
      final date = dateFor(m.year, m.month, day, rule, isHoliday: isHoliday);
      if (date.isAfter(t)) continue;
      out.add((key, date));
    }
    return out;
  }

  /// Gajian berikutnya yang akan dicatat: (tanggal sebenarnya, tanggal asli).
  static (DateTime date, DateTime nominal) next({
    required DateTime today,
    required int day,
    required PaydayRule rule,
    String start = '',
    String last = '',
    IsHoliday isHoliday = _noHoliday,
  }) {
    final t = DateTime(today.year, today.month, today.day);
    final startDay = DateTime.tryParse(start) ?? t;
    for (var i = -1; i < 24; i++) {
      final m = DateTime(t.year, t.month + i);
      if (last.isNotEmpty && monthKey(m).compareTo(last) <= 0) continue;
      final nom = nominal(m.year, m.month, day);
      if (!nom.isAfter(startDay)) continue;
      final date = dateFor(m.year, m.month, day, rule, isHoliday: isHoliday);
      if (!date.isBefore(t)) return (date, nom);
    }
    final m = DateTime(t.year, t.month + 1);
    return (dateFor(m.year, m.month, day, rule, isHoliday: isHoliday), nominal(m.year, m.month, day));
  }
}

/// Mencatat gaji otomatis. Dipanggil saat app dibuka/kembali aktif dan
/// sekali sehari di background (WorkManager), walau app ditutup.
class SalaryService {
  static const _ns = 'b1f6d1a2-6b55-4c1e-9d0a-4f2b8c3e7a11';

  /// ID tetap per user & bulan: dicatat di dua HP pun tetap satu transaksi.
  static String txnId(String userKey, String monthKey) =>
      const Uuid().v5(_ns, 'salary:${userKey.toLowerCase()}:$monthKey');

  static bool _running = false;

  /// Kembalikan jumlah gaji yang baru dicatat.
  static Future<int> runDue({String userKey = 'local', DateTime? now}) async {
    if (_running) return 0;
    _running = true;
    try {
      var s = await SettingsStore.load();
      if (!s.salaryAuto || s.salaryAmount <= 0) return 0;
      final today = now ?? DateTime.now();
      final holidays = await HolidayService.load();
      final due = Payday.due(
        today: today,
        day: s.salaryDay,
        rule: PaydayRule.of(s.salaryRule),
        start: s.salaryStart,
        last: s.salaryLast,
        isHoliday: holidayCheck(holidays, cutiBersama: s.salaryCuti),
      );
      if (due.isEmpty) return 0;

      final accounts = await LocalDb.instance.accounts();
      final acc = accounts.any((a) => a.id == s.salaryAccountId)
          ? s.salaryAccountId
          : null;
      var added = 0;
      for (final (key, date) in due) {
        final id = txnId(userKey, key);
        // Sudah ada (dari HP lain / pernah dihapus user)? Jangan dibuat lagi.
        if (!await LocalDb.instance.exists(id)) {
          final at = DateTime(date.year, date.month, date.day, 8);
          final t = Txn(
            id: id,
            type: TxType.income,
            amount: s.salaryAmount,
            category: 'gaji',
            note: 'Gaji otomatis',
            occurredAt: at,
            updatedAt: DateTime.now(),
            accountId: acc,
          );
          await LocalDb.instance.upsert(t);
          added++;
          await NotificationService.salaryRecorded(t);
        }
        s = s.copyWith(salaryLast: key);
      }
      await SettingsStore.save(s);
      return added;
    } finally {
      _running = false;
    }
  }
}
