import 'package:uuid/uuid.dart';

import '../data/db.dart';
import '../data/models.dart';

/// Mencatat biaya admin & bunga bulanan rekening secara otomatis.
///
/// ID transaksi deterministik (uuid v5) per rekening per bulan, jadi tidak
/// tercatat dobel di beberapa HP, dan tidak dibuat ulang bila user
/// menghapusnya.
class BankAutoService {
  static const _ns = '6f1d2a44-8b1e-4c55-9a51-3f0b7d1c9e20';

  static String feeId(String user, String acc, String month) =>
      const Uuid().v5(_ns, 'fee:${user.toLowerCase()}:$acc:$month');
  static String interestId(String user, String acc, String month) =>
      const Uuid().v5(_ns, 'int:${user.toLowerCase()}:$acc:$month');

  static String monthKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  /// Tanggal potong di bulan [y]/[m]: 0 = akhir bulan; 31 di bulan pendek
  /// menjadi hari terakhir.
  static DateTime dateIn(int y, int m, int day) {
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, day <= 0 || day > last ? last : day);
  }

  /// Jadwal yang jatuh tempo: (kunci bulan, tanggal). Maks. 3 bulan ke
  /// belakang, tanggal sudah lewat/hari ini, dan tidak sebelum [start].
  /// [every] > 1 atau [afterStart]: hanya tiap [every] bulan sejak bulan
  /// mulai (bunga deposito dibayar saat jatuh tempo, bukan di bulan
  /// penempatan).
  static List<(String, DateTime)> due({
    required DateTime today,
    required int day,
    required String start,
    int every = 1,
    bool afterStart = false,
  }) {
    final s = DateTime.tryParse(start);
    if (s == null) return const [];
    final startDay = DateTime(s.year, s.month, s.day);
    final t = DateTime(today.year, today.month, today.day);
    final out = <(String, DateTime)>[];
    for (var k = 3; k >= 0; k--) {
      final d = dateIn(today.year, today.month - k, day);
      if (d.isBefore(startDay) || d.isAfter(t)) continue;
      final diff = (d.year - s.year) * 12 + d.month - s.month;
      if ((every > 1 || afterStart) && (diff < every || diff % every != 0)) {
        continue;
      }
      out.add((monthKey(d), d));
    }
    return out;
  }

  /// Rincian bunga satu periode: kotor, pajak, bersih (Rp, dibulatkan ke
  /// bawah) dan bunga yang dipakai (basis poin).
  ///
  /// [bankBalance]: total saldo di bank yang sama, untuk batas pajak
  /// Rp 7,5 juta. [fraction]: porsi periode (mis. bulan pertama yang baru
  /// berjalan sebagian).
  static ({int gross, int tax, int net, int bp}) interest(
    int balance,
    AccountAuto a, {
    int? bankBalance,
    double fraction = 1,
  }) {
    final bp = a.rateFor(balance);
    if (bp <= 0 || balance <= 0) return (gross: 0, tax: 0, net: 0, bp: bp);
    final gross = (a.yearlyInterest(balance) * a.every / 12 * fraction).floor();
    final taxable =
        a.tax && (bankBalance ?? balance) > AccountAuto.taxThreshold;
    final tax = taxable ? (gross * AccountAuto.taxRate).floor() : 0;
    return (gross: gross, tax: tax, net: gross - tax, bp: bp);
  }

  /// Bunga bersih sebulan (kompatibel dengan versi awal).
  static int monthlyInterest(int balance, AccountAuto a) =>
      interest(balance, a).net;

  static bool _running = false;

  /// Mencatat yang jatuh tempo. Hasil: jumlah transaksi baru.
  static Future<int> runDue({String userKey = 'local', DateTime? now}) async {
    if (_running) return 0;
    _running = true;
    try {
      final today = now ?? DateTime.now();
      final accounts0 = (await LocalDb.instance.accounts())
          .where((a) => !a.deleted)
          .toList();
      final accounts = accounts0.where((a) => a.auto.active).toList();
      if (accounts.isEmpty) return 0;
      final all = await LocalDb.instance.all();
      var added = 0;
      for (final a in accounts) {
        final cfg = a.auto;
        // Bunga dulu (dihitung dari saldo sebelum admin bulan itu).
        if (cfg.hasRate) {
          final payDay = cfg.rateDay;
          for (final (month, d) in due(
            today: today,
            day: payDay,
            start: cfg.start,
            every: cfg.every,
            afterStart: cfg.deposit,
          )) {
            final id = interestId(userKey, a.id, month);
            if (await LocalDb.instance.exists(id)) continue;
            final at = DateTime(d.year, d.month, d.day, 20);
            final bal = _balanceAt(a, all, at);
            var bankBal = bal;
            if (cfg.bank.isNotEmpty) {
              bankBal = 0;
              for (final o in accounts0) {
                if (o.auto.bank.toLowerCase() == cfg.bank.toLowerCase()) {
                  bankBal += _balanceAt(o, all, at);
                }
              }
            }
            // Tabungan yang baru dimulai di bulan ini: bunga sebagian bulan.
            var fraction = 1.0;
            final s0 = DateTime.tryParse(cfg.start);
            if (!cfg.deposit &&
                s0 != null &&
                s0.year == d.year &&
                s0.month == d.month) {
              final days = DateTime(d.year, d.month + 1, 0).day;
              fraction = ((d.day - s0.day + 1) / days).clamp(0.0, 1.0);
            }
            final r = interest(
              bal,
              cfg,
              bankBalance: bankBal,
              fraction: fraction,
            );
            if (r.net <= 0) continue;
            final t = Txn(
              id: id,
              type: TxType.income,
              amount: r.net,
              category: 'investasi',
              note:
                  '${cfg.deposit ? 'Bunga deposito' : 'Bunga'} ${a.name}'
                  '${r.tax > 0 ? ' (bersih)' : ''}',
              occurredAt: at,
              updatedAt: DateTime.now(),
              accountId: a.id,
            );
            await LocalDb.instance.upsert(t);
            all.add(t);
            added++;
          }
        }
        if (cfg.fee > 0) {
          for (final (month, d) in due(
            today: today,
            day: cfg.feeDay,
            start: cfg.start,
          )) {
            final id = feeId(userKey, a.id, month);
            if (await LocalDb.instance.exists(id)) continue;
            // Gratis admin bila saldo akhir bulan sebelumnya cukup
            // (mis. BSI Easy Wadiah: saldo akhir bulan >= Rp 1 juta).
            if (cfg.waive > 0) {
              final ref = cfg.feeDay == 0
                  ? DateTime(d.year, d.month, d.day, 20)
                  : DateTime(d.year, d.month, 0, 23, 59);
              if (_balanceAt(a, all, ref) >= cfg.waive) continue;
            }
            final t = Txn(
              id: id,
              type: TxType.expense,
              amount: cfg.fee,
              category: 'tagihan',
              note: 'Biaya admin ${a.name}',
              occurredAt: DateTime(d.year, d.month, d.day, 20, 1),
              updatedAt: DateTime.now(),
              accountId: a.id,
            );
            await LocalDb.instance.upsert(t);
            all.add(t);
            added++;
          }
        }
      }
      return added;
    } finally {
      _running = false;
    }
  }

  static int _balanceAt(Account a, List<Txn> all, DateTime at) {
    var b = a.opening;
    for (final t in all) {
      if (t.deleted || t.accountId != a.id || t.occurredAt.isAfter(at)) {
        continue;
      }
      b += t.type == TxType.income ? t.amount : -t.amount;
    }
    return b;
  }
}
