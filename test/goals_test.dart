import 'package:dompetku/data/goals.dart';
import 'package:dompetku/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 20);

  test('kebiasaan menabung: rata-rata 3 bulan lengkap terakhir', () {
    // lama -> baru, terakhir = bulan berjalan (diabaikan)
    final (avg, basis) = GoalPlan.savingHabit([
      (0, 0), // kosong, diabaikan
      (10000000, 9000000), // +1jt (tidak dipakai, > 3 bulan)
      (10000000, 7000000), // +3jt
      (10000000, 8000000), // +2jt
      (10000000, 6000000), // +4jt
      (5000000, 1000000), // bulan berjalan
    ]);
    expect(basis, 3);
    expect(avg, 3000000);
  });

  test('belum ada bulan lengkap -> pakai bulan berjalan', () {
    final (avg, basis) = GoalPlan.savingHabit([(0, 0), (4000000, 1500000)]);
    expect(basis, 0);
    expect(avg, 2500000);
  });

  test('estimasi beli rumah', () {
    final p = GoalPlan(
        saved: 50000000, target: 500000000, monthlySaving: 3000000,
        basisMonths: 3, now: now);
    expect(p.remaining, 450000000);
    expect(p.monthsNeeded, 150);
    expect(durationLabel(150), '12 tahun 6 bulan');
    expect(p.eta, DateTime(2039, 6));
  });

  test('tenggat: kebutuhan per bulan & status', () {
    final p = GoalPlan(
        saved: 0, target: 120000000, monthlySaving: 3000000,
        basisMonths: 3, now: now, deadline: DateTime(2029, 12, 1));
    expect(p.monthsToDeadline, 36);
    expect(p.requiredPerMonth, 3333334);
    expect(p.onTrack, isFalse);
  });

  test('tidak menabung -> tidak bisa diperkirakan', () {
    final p = GoalPlan(
        saved: 0, target: 1000000, monthlySaving: -200000, basisMonths: 2, now: now);
    expect(p.monthsNeeded, isNull);
    expect(p.eta, isNull);
  });

  test('saldo rekening dihitung dari transaksi', () {
    final t0 = DateTime(2026, 12, 1);
    final accs = [Account(id: 'a', name: 'BCA', opening: 1000000, updatedAt: t0)];
    Txn tx(String id, TxType type, int amt, {String? acc = 'a', bool del = false}) => Txn(
        id: id, type: type, amount: amt, category: 'lainnya',
        occurredAt: t0, updatedAt: t0, accountId: acc, deleted: del);
    final b = computeBalances(accs, [
      tx('1', TxType.expense, 200000),
      tx('2', TxType.income, 50000),
      tx('3', TxType.expense, 999, acc: null),
      tx('4', TxType.expense, 100000, del: true),
    ]);
    expect(b['a'], 850000);
  });

  test('goal json defensif', () {
    expect(Goal.fromJson({'id': 'x'}), isNull);
    final g = Goal.fromJson({'id': 'x', 'name': 'Rumah', 'target': -5, 'deadline': '2030-01-01'});
    expect(g!.target, 0);
    expect(g.deadline, DateTime(2030));
  });
}
