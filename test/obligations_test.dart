import 'package:dompetku/data/models.dart';
import 'package:dompetku/data/obligations.dart';
import 'package:dompetku/data/settings_store.dart';
import 'package:dompetku/services/insights.dart';
import 'package:flutter_test/flutter_test.dart';

Obligation motor({int paid = 6, String start = '2026-12', bool auto = false}) =>
    Obligation(
      id: 'o1',
      name: 'Kredit motor',
      amount: 850000,
      dueDay: 25,
      tenor: 24,
      paidBefore: paid,
      start: start,
      autoPay: auto,
    );

String pid(String m) => Obligation.paymentId('o1', m);

void main() {
  final today = DateTime(2026, 12, 20);

  group('Jadwal', () {
    test('ID pembayaran tetap per kewajiban & bulan', () {
      expect(pid('2026-12'), pid('2026-12'));
      expect(pid('2026-12'), isNot(pid('2027-01')));
      expect(Obligation.paymentId('o2', '2026-12'), isNot(pid('2026-12')));
    });

    test('tgl 31 di bulan pendek -> tanggal terakhir', () {
      final o = motor().copyWith(dueDay: 31);
      expect(o.dueDate(DateTime(2027, 2)), DateTime(2027, 2, 28));
    });

    test('bulan pertama: jatuh tempo sudah lewat -> mulai bulan depan', () {
      expect(ObligationStatus.firstMonth(25, today), '2026-12');
      expect(ObligationStatus.firstMonth(5, today), '2027-01');
      expect(ObligationStatus.firstMonth(20, today), '2026-12'); // hari ini
    });

    test('tenor 24, sudah 6 kali: 18 bulan lagi, lunas Mei 2028', () {
      final s = ObligationStatus(motor(), {}, today: today);
      expect(s.paidCount, 6);
      expect(s.remainingCount, 18);
      expect(s.remainingAmount, 18 * 850000);
      expect(s.nextMonth, DateTime(2026, 12));
      expect(s.nextNumber, 7);
      expect(s.payoffMonth, DateTime(2028, 5));
      expect(s.state, DueState.upcoming);
      expect(s.daysLeft, 5);
    });

    test('dibayar -> pembayaran berikutnya bulan depan, bulan ini lunas', () {
      final s = ObligationStatus(motor(), {pid('2026-12')}, today: today);
      expect(s.paidCount, 7);
      expect(s.nextMonth, DateTime(2027, 1));
      expect(s.nextNumber, 8);
      expect(s.state, DueState.paid);
      expect(s.thisMonthPaid, true);
    });

    test('terlambat & H-3', () {
      final late = ObligationStatus(motor(), {}, today: DateTime(2026, 12, 27));
      expect(late.state, DueState.overdue);
      expect(late.daysLeft, -2);
      final soon = ObligationStatus(motor(), {}, today: DateTime(2026, 12, 23));
      expect(soon.state, DueState.dueSoon);
    });

    test('bulan yang terlewat tetap ditagih lebih dulu', () {
      final o = motor(start: '2026-10');
      final s = ObligationStatus(o, {pid('2026-12')}, today: today);
      expect(s.nextMonth, DateTime(2026, 10));
      expect(s.state, DueState.overdue);
    });

    test('lunas setelah pembayaran terakhir', () {
      final o = motor(paid: 23);
      final s = ObligationStatus(o, {pid('2026-12')}, today: today);
      expect(s.finished, true);
      expect(s.nextMonth, isNull);
      expect(s.payoffMonth, isNull);
      expect(o.indexOf(DateTime(2027, 1)), isNull);
    });

    test('tanpa akhir (sewa): selalu ada tagihan, tanpa sisa utang', () {
      final o = motor(paid: 0).copyWith(tenor: 0, paidBefore: 0);
      final s = ObligationStatus(o, {}, today: today);
      expect(s.remainingCount, isNull);
      expect(o.indexOf(DateTime(2040, 1)), isNotNull);
      expect(ObligationSummary([s]).remainingDebt, 0);
    });
  });

  group('JSON', () {
    test('bolak-balik', () {
      final o = motor(auto: true).copyWith(accountId: 'acc', kind: ObligationKind.kendaraan);
      final back = Obligation.fromJson(o.toJson())!;
      expect(back.toJson(), o.toJson());
    });

    test('data rusak dibuang / dibatasi', () {
      expect(Obligation.fromJson({'id': 'x', 'name': '', 'amount': 1}), isNull);
      expect(Obligation.fromJson('bukan map'), isNull);
      final o = Obligation.fromJson({
        'id': 'x', 'name': 'A', 'amount': -5, 'day': 99,
        'tenor': 99999, 'paid': 99999, 'start': 'kemarin', 'kind': '??',
      })!;
      expect(o.amount, 1);
      expect(o.dueDay, 31);
      expect(o.tenor, Obligation.maxTenor);
      expect(o.paidBefore, Obligation.maxTenor);
      expect(Obligation.parseMonth(o.start), isNotNull);
      expect(o.kind, ObligationKind.lainnya);
    });
  });

  group('Batas aman harian', () {
    Txn tx(String id, int amount, DateTime at, {TxType type = TxType.expense}) =>
        Txn(id: id, type: type, amount: amount, category: 'makan',
            occurredAt: at, updatedAt: at);

    test('cicilan bulan ini disisihkan, dan membayarnya tidak mengubah batas', () {
      final now = DateTime(2026, 12, 20, 10);
      final settings = AppSettings(obligations: [motor()]);
      final gaji = tx('g', 10000000, DateTime(2026, 12, 1), type: TxType.income);

      final before = Insights([gaji], settings, now: now);
      // (10 jt − 850 rb) / 12 hari tersisa
      expect(before.safeDaily, ((10000000 - 850000) / 12).floor());
      expect(before.spendable, 10000000 - 850000);

      final pay = tx(pid('2026-12'), 850000, now);
      final after = Insights([gaji, pay], settings, now: now);
      expect(after.safeDaily, before.safeDaily);
      expect(after.todayFlexible, 0); // bayar cicilan bukan "belanja hari ini"
      expect(after.todayProgress, 0);
      expect(after.spendable, before.spendable);
    });
  });
}
