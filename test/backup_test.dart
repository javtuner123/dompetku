import 'dart:convert';

import 'package:dompetku/data/backup.dart';
import 'package:dompetku/data/debts.dart';
import 'package:dompetku/data/items.dart';
import 'package:dompetku/data/models.dart';
import 'package:dompetku/data/obligations.dart';
import 'package:dompetku/data/settings_store.dart';
import 'package:dompetku/services/backup_service.dart';
import 'package:dompetku/services/bank_auto_service.dart';
import 'package:dompetku/services/salary_service.dart';
import 'package:dompetku/ui/backup_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

const bca = '11111111-1111-4111-8111-111111111111';
const krom = '22222222-2222-4222-8222-222222222222';
const owe = '33333333-3333-4333-8333-333333333333';
const motor = '44444444-4444-4444-8444-444444444444';
const tx = '55555555-5555-4555-8555-555555555555';
const move = '66666666-6666-4666-8666-666666666666';
const newUid = '77777777-7777-4777-8777-777777777777';

final at = DateTime(2026, 11, 5, 9);

Map<String, Object?> txn(String id, {String? acc = bca, int amount = 15000}) => Txn(
      id: id,
      type: TxType.expense,
      amount: amount,
      category: 'makan',
      note: 'Molen',
      occurredAt: at,
      updatedAt: at,
      accountId: acc,
    ).toDb();

Backup sample() => Backup(
      created: DateTime(2026, 12, 24),
      owner: Backup.ownerOf('lama'),
      user: 'a@contoh.test',
      settings: {'name': 'Rina', 'salary_account': bca, 'default_account': bca},
      rows: {
        'transactions': [
          txn(tx),
          txn(SalaryService.txnId('a@contoh.test', '2026-11')),
          txn(BankAutoService.feeId('a@contoh.test', bca, '2026-11')),
          txn(Obligation.paymentId(motor, '2026-10')),
          txn(Debt.paymentId(owe, 0)),
          txn(Debt.originId(owe)),
        ],
        'accounts': [
          for (final (id, n) in [(bca, 'BCA'), (krom, 'Krom')])
            Account(id: id, name: n, opening: 100000, updatedAt: at).toDb(),
        ],
        'transfers': [
          {
            'id': move, 'from_id': bca, 'to_id': krom, 'amount': 5000, 'note': '', //
            'occurred_at': at.millisecondsSinceEpoch, 'updated_at': 5, 'deleted': 0, 'synced': 1,
          },
        ],
        'debts': [
          Debt(id: owe, person: 'Budi', kind: DebtKind.utang, amount: 50000, payCount: 1, date: at)
              .toDb(at),
        ],
        'items': [
          Item(Item.obligation, motor, const Obligation(
                  id: motor, name: 'Motor', amount: 750000, dueDay: 5, start: '2026-01', accountId: bca)
              .toJson()).toDb(at),
          const Item(Item.word, 'gacoan', {'c': 'makan', 't': false}).toDb(at),
        ],
      },
    );

Backup roundTrip(Backup b) => Backup.decode(utf8.encode(b.encode()));

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('isi file sama dengan aslinya', () {
    final a = sample(), b = roundTrip(a);
    for (final t in Backup.tables) {
      expect(b.rows[t], [for (final r in a.rows[t]!) {...r, 'synced': 0}], reason: t);
    }
    expect((b.broken, b.owner, b.user), (0, a.owner, a.user));
  });

  test('bukan cadangan, terpotong, atau dari versi lebih baru ditolak', () {
    final full = sample().encode();
    for (final s in ['', 'halo', '[]', '{}', full.substring(0, full.length ~/ 2)]) {
      expect(() => Backup.decode(utf8.encode(s)), throwsA(isA<BackupError>()), reason: s);
    }
    expect(() => Backup.decode([0xff, 0xd8, 0x00]), throwsA(isA<BackupError>()));
    final next = {...jsonDecode(full) as Map, 'format': 2};
    expect(() => Backup.decode(utf8.encode(jsonEncode(next))),
        throwsA(isA<BackupError>().having((e) => e.message, 'pesan', contains('lebih baru'))));
  });

  test('baris yang akan ditolak server dilewati, sisanya tetap masuk', () {
    final o = jsonDecode(sample().encode()) as Map<String, dynamic>;
    final t = o['tables'] as Map<String, dynamic>;
    final good = (t['transactions'] as List).first as Map;
    t['transactions'] = [
      good,
      {...good, 'id': 'bukan-uuid'},
      {...good, 'id': krom, 'amount': 0},
      {...good, 'id': bca, 'type': 'palsu'},
      {...good, 'id': owe, 'amount': 1.5},
      'x',
    ];
    (t['transfers'] as List).add({...(t['transfers'] as List).first as Map, 'id': tx, 'to_id': bca});
    (t['items'] as List).add({'id': 'kata:', 'kind': 'kata', 'data': '{}', 'updated_at': 1});
    final b = Backup.decode(utf8.encode(jsonEncode(o)));
    expect(b.rows['transactions']!.length, 1);
    expect(b.rows['transfers']!.length, 1);
    expect(b.rows['items']!.length, 2);
    expect(b.broken, 7);
  });

  test('jam yang terlalu maju tidak mengunci catatan', () {
    final a = sample();
    a.rows['transactions']!.first['updated_at'] =
        DateTime.now().add(const Duration(days: 900)).millisecondsSinceEpoch;
    final b = roundTrip(a);
    expect(b.rows['transactions']!.first['updated_at'] as int,
        lessThanOrEqualTo(DateTime.now().millisecondsSinceEpoch));
  });

  test('akun lain: id baru, semua hubungannya tetap tersambung', () {
    final a = sample(), b = a.forAccount(newUid, 'b@contoh.test');
    final oldIds = {for (final t in Backup.tables.take(4)) for (final r in a.rows[t]!) r['id']};
    final newIds = {for (final t in Backup.tables.take(4)) for (final r in b.rows[t]!) r['id']};
    expect(newIds.length, oldIds.length);
    expect(newIds.intersection(oldIds), isEmpty);

    final acc = b.rows['accounts']!.first['id'] as String;
    final debt = b.rows['debts']!.single['id'] as String;
    final obl = Item.fromDb(b.rows['items']!.first);
    final ids = [for (final r in b.rows['transactions']!) r['id']];
    expect(ids[1], SalaryService.txnId('b@contoh.test', '2026-11'));
    expect(ids[2], BankAutoService.feeId('b@contoh.test', acc, '2026-11'));
    expect(ids[3], Obligation.paymentId(obl.key, '2026-10'));
    expect(ids[4], Debt.paymentId(debt, 0));
    expect(ids[5], Debt.originId(debt));
    expect(b.rows['transactions']!.every((r) => r['account_id'] == acc), true);
    expect(b.rows['transfers']!.single['from_id'], acc);
    expect((obl.data['id'], obl.data['account_id']), (obl.key, acc));
    expect(b.rows['items']!.last['id'], 'kata:gacoan');
    expect((b.settings['salary_account'], b.settings['default_account']), (acc, acc));

    // Dipulihkan dua kali = id yang sama, jadi tidak ganda.
    expect(a.forAccount(newUid, 'b@contoh.test').encode(), b.encode());
    // Hasilnya tetap cadangan yang sah.
    expect(roundTrip(b).broken, 0);
  });

  test('file dari akun ini tidak diubah, dari akun lain disalin', () async {
    final bytes = Uint8List.fromList(utf8.encode(sample().encode()));
    final same = await BackupService.prepare(bytes, uid: 'lama', user: 'a@contoh.test');
    expect((same.otherAccount, same.backup.rows['debts']!.single['id']), (false, owe));
    final other = await BackupService.prepare(bytes, uid: newUid, user: 'b@contoh.test');
    expect(other.otherAccount, true);
    expect(other.backup.rows['debts']!.single['id'], isNot(owe));
  });

  test('pengaturan yang sudah diisi tidak ditimpa', () {
    final old = AppSettingsFill.from({
      'name': 'Lama', 'monthly_budget': 5000000, 'salary_amount': 7000000, //
      'salary_auto': true, 'salary_day': 28, 'salary_account': bca, 'salary_last': '2026-11',
    });
    final a = old.into(const AppSettings(name: 'Baru'));
    expect((a.name, a.monthlyBudget, a.salaryDay, a.salaryAccountId, a.salaryLast),
        ('Baru', 5000000, 28, bca, '2026-11'));
    const mine = AppSettings(
        name: 'Baru', monthlyBudget: 1, emergencyFund: 1, salaryAmount: 1, salaryAccountId: krom);
    expect(identical(old.into(mine), mine), true);
  });

  testWidgets('isi cadangan dicek dulu sebelum dipulihkan', (t) async {
    bool? result;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          child: const Text('buka'),
          onPressed: () async => result = await showModalBottomSheet<bool>(
            context: c,
            isScrollControlled: true,
            builder: (_) => Material(
              child: RestoreSheet(sample(), const RestorePlan({'transactions': 4}, 3)),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('buka'));
    await t.pumpAndSettle();
    expect(find.text('Cadangan 24 Desember 2026'), findsOneWidget);
    expect(find.text('Pulihkan 4 catatan'), findsOneWidget);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(find.text('Pulihkan 7 catatan'));
    await t.pumpAndSettle();
    expect(result, true);
  });

  testWidgets('tidak ada yang hilang: tombolnya mati', (t) async {
    await t.pumpWidget(MaterialApp(
        home: Material(child: RestoreSheet(sample(), const RestorePlan({}, 0)))));
    expect(find.text('Semua isinya sudah ada di HP ini.'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });
}
