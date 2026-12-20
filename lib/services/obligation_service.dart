import 'package:shared_preferences/shared_preferences.dart';

import '../data/db.dart';
import '../data/models.dart';
import '../data/obligations.dart';
import '../data/settings_store.dart';
import 'notification_service.dart';

/// Autodebet cicilan + pengingat jatuh tempo. Dipanggil saat app dibuka dan
/// sekali sehari di background (WorkManager), walau app ditutup.
class ObligationService {
  static bool _running = false;

  /// Catatan transaksi pembayaran, mis. "Cicilan Motor (7/24)".
  static String note(Obligation o, DateTime month) {
    final n = o.numberOf(month);
    final part = n == null
        ? ''
        : o.tenor > 0
        ? ' ($n/${o.tenor})'
        : '';
    return '${o.name}$part';
  }

  static Txn payment(
    Obligation o,
    DateTime month, {
    int? amount,
    DateTime? at,
    String? accountId,
  }) {
    final now = DateTime.now();
    final due = o.dueDate(month);
    return Txn(
      id: Obligation.paymentId(o.id, Obligation.monthKey(month)),
      type: TxType.expense,
      amount: amount ?? o.amount,
      category: 'tagihan',
      note: note(o, month),
      occurredAt: at ?? DateTime(due.year, due.month, due.day, 9),
      updatedAt: now,
      accountId: accountId ?? o.accountId,
    );
  }

  /// Kembalikan jumlah pembayaran autodebet yang baru dicatat.
  static Future<int> runDue({DateTime? now}) async {
    if (_running) return 0;
    _running = true;
    try {
      final s = await SettingsStore.load();
      if (s.obligations.isEmpty) return 0;
      final today = now ?? DateTime.now();
      final t = DateTime(today.year, today.month, today.day);
      final accounts = {for (final a in await LocalDb.instance.accounts()) a.id};
      var added = 0;

      for (final o in s.obligations.where((o) => o.autoPay)) {
        // Paling jauh 3 bulan ke belakang (kalau HP lama mati).
        for (var i = -3; i <= 0; i++) {
          final m = DateTime(t.year, t.month + i);
          if (o.indexOf(m) == null) continue;
          if (o.dueDate(m).isAfter(t)) continue;
          final id = Obligation.paymentId(o.id, Obligation.monthKey(m));
          // Termasuk yang dihapus: pembayaran yang dibatalkan tidak dibuat ulang.
          if (await LocalDb.instance.exists(id)) continue;
          final acc = accounts.contains(o.accountId) ? o.accountId : null;
          await LocalDb.instance.upsert(payment(o, m).copyWith(accountId: acc));
          added++;
        }
      }
      if (added > 0) await NotificationService.obligationPaid(added);

      await _remind(s.obligations, t);
      return added;
    } finally {
      _running = false;
    }
  }

  /// Sekali sehari: kewajiban yang belum dibayar & jatuh tempo besok, hari
  /// ini, atau sudah lewat (maks. 7 hari). Tanpa nominal.
  static Future<void> _remind(List<Obligation> list, DateTime t) async {
    final p = await SharedPreferences.getInstance();
    final key = '${Obligation.monthKey(t)}-${t.day.toString().padLeft(2, '0')}';
    if (p.getString('obl_notified') == key) return;

    final ids = (await LocalDb.instance.all()).map((x) => x.id).toSet();
    final sum = ObligationSummary.of(
      [for (final o in list) if (o.remind && !o.autoPay) o],
      ids,
      today: t,
    );
    final due = sum.items.where((x) {
      final d = x.nextDue;
      if (d == null) return false;
      final days = d.difference(t).inDays;
      return days <= 1 && days >= -7;
    }).toList();
    if (due.isEmpty) return;
    await p.setString('obl_notified', key);
    final late = due.where((x) => x.daysLeft < 0).length;
    final today = due.where((x) => x.daysLeft == 0).length;
    final String title;
    if (late > 0) {
      title = late == 1 ? 'Ada cicilan yang terlambat' : '$late cicilan terlambat';
    } else if (today > 0) {
      title = today == 1 ? 'Cicilan jatuh tempo hari ini' : '$today cicilan jatuh tempo hari ini';
    } else {
      title = due.length == 1 ? 'Cicilan jatuh tempo besok' : '${due.length} cicilan jatuh tempo besok';
    }
    final names = due.take(3).map((x) => x.o.name).join(', ');
    await NotificationService.obligationDue(title, '$names. Ketuk untuk menandai sudah dibayar.');
  }
}
