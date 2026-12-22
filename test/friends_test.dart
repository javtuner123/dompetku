import 'package:dompetku/data/models.dart';
import 'package:dompetku/data/settings_store.dart';
import 'package:dompetku/services/friends_service.dart';
import 'package:dompetku/services/insights.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Txn tx(String id, int amount, DateTime at, {TxType type = TxType.expense}) =>
      Txn(id: id, type: type, amount: amount, category: 'makan',
          occurredAt: at, updatedAt: at);

  test('statistik untuk teman: persen & hari, tanpa nominal', () {
    final now = DateTime(2026, 12, 21, 10);
    final ins = Insights([
      tx('g', 10000000, DateTime(2026, 12, 1), type: TxType.income),
      tx('a', 100000, DateTime(2026, 12, 19)),
      tx('b', 100000, DateTime(2026, 12, 20)),
      tx('c', 100000, DateTime(2026, 12, 21)),
    ], const AppSettings(), now: now);
    final s = FriendStats.of(ins);
    expect(s.month, '2026-12');
    expect(s.savingPct, 97);
    expect(s.recordedDays, 4);
    expect(s.streak, 3);
    final json = s.toJson();
    expect(json.values.any((v) => v == 10000000 || v == 100000), false);
    expect(FriendStats.fromJson(json)!.streak, 3);
  });

  test('data server rusak dibatasi / dibuang', () {
    expect(FriendStats.fromJson({'m': '2026-12', 'sp': 900, 'st': -4})!.savingPct, 100);
    expect(FriendStats.fromJson('x'), isNull);
    expect(Friend.fromJson({'link': 1}), isNull);
    final g = SharedGoal.fromJson({
      'id': 'g1', 'name': 'Liburan', 'target': 3000000, 'collected': 1000000,
      'mine': true,
      'members': [
        {'user': 'u1', 'name': 'A', 'me': true, 'total': 600000},
        {'user': 'u2', 'name': 'B', 'total': 400000},
        {'name': 'tanpa id'},
      ],
    })!;
    expect(g.members.length, 2);
    expect(g.remaining, 2000000);
    expect(g.sharePerMember, 1000000);
    expect(g.progress, closeTo(1 / 3, 1e-9));
  });

  test('tempat menyimpan tabungan bersama', () {
    final own = SharedGoal.fromJson({
      'id': 'g', 'name': 'Bali', 'target': 100, 'bank_mode': 'own',
      'members': [
        {'user': 'u1', 'name': 'A', 'me': true, 'bank': 'Jago'},
        {'user': 'u2', 'name': 'B'},
      ],
    })!;
    expect(own.ownBanks, true);
    expect(own.myself!.bank, 'Jago');
    expect(own.members.last.bank, '');
    // Server lama tanpa kolom baru = satu rekening yang sudah ada.
    final old = SharedGoal.fromJson({'id': 'g', 'name': 'x', 'target': 1, 'bank': 'BCA'})!;
    expect(old.ownBanks, false);
    expect(old.bankOpen, true);
  });
}
