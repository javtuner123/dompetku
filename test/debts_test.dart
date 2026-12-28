import 'package:dompetku/data/debts.dart';
import 'package:dompetku/data/models.dart';
import 'package:dompetku/data/settings_store.dart';
import 'package:dompetku/services/debt_parser.dart';
import 'package:dompetku/services/insights.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Kalimat utang/piutang', () {
    void check(String text, DebtKind kind, String person, int? amount,
        {bool payment = false}) {
      final d = DebtParser.parse(text);
      expect(d, isNotNull, reason: text);
      expect(d!.kind, kind, reason: text);
      expect(d.person, person, reason: text);
      expect(d.amount, amount, reason: text);
      expect(d.payment, payment, reason: text);
    }

    test('utang (aku berutang)', () {
      check('utang A 50rb', DebtKind.utang, 'A', 50000);
      check('hutang ke Budi 100 ribu', DebtKind.utang, 'Budi', 100000);
      check('saya pinjam uang ke Budi 200rb', DebtKind.utang, 'Budi', 200000);
      check('Budi minjemin saya 75rb', DebtKind.utang, 'Budi', 75000);
      check('aku ngutang sama pak Joko lima puluh ribu', DebtKind.utang, 'Pak Joko', 50000);
    });

    test('piutang (orang berutang ke aku)', () {
      check('A utang sama saya 50rb', DebtKind.piutang, 'A', 50000);
      check('A pinjam sama saya 50rb', DebtKind.piutang, 'A', 50000);
      check('Rina pinjam ke aku 30rb', DebtKind.piutang, 'Rina', 30000);
      check('Budi utang 50rb', DebtKind.piutang, 'Budi', 50000);
      check('pinjemin Dodi 100rb', DebtKind.piutang, 'Dodi', 100000);
      check('kasih pinjam Sari 25rb', DebtKind.piutang, 'Sari', 25000);
      check('piutang Andi 40rb', DebtKind.piutang, 'Andi', 40000);
    });

    test('pembayaran', () {
      check('bayar utang ke Budi 20rb', DebtKind.utang, 'Budi', 20000, payment: true);
      check('Budi bayar utang 20rb', DebtKind.piutang, 'Budi', 20000, payment: true);
      check('Rina balikin 10rb', DebtKind.piutang, 'Rina', 10000, payment: true);
    });

    test('bahasa santai', () {
      check('ada orang utang ke saya atas nama Andi dengan nominal 500 rb',
          DebtKind.piutang, 'Andi', 500000);
      check('tadi si Andi minjem duit gue 500rb', DebtKind.piutang, 'Andi', 500000);
      check('Andi ngutang 500 ribu ke aku kemarin', DebtKind.piutang, 'Andi', 500000);
      check('uang saya dipinjam Rina 200rb', DebtKind.piutang, 'Rina', 200000);
      check('temen gue namanya Doni pinjam 100rb', DebtKind.piutang, 'Doni', 100000);
      check('Andi punya utang ke aku 300rb', DebtKind.piutang, 'Andi', 300000);
      check('Andi utang buat beli bensin ke saya 50rb', DebtKind.piutang, 'Andi', 50000);
      check('aku punya utang sama pak Joko 1 juta', DebtKind.utang, 'Pak Joko', 1000000);
      check('gue dipinjemin Sari 150rb', DebtKind.utang, 'Sari', 150000);
      check('ditalangin Bima makan 75rb', DebtKind.utang, 'Bima', 75000);
      check('utangku ke Andi 500rb', DebtKind.utang, 'Andi', 500000);
      check('aku utang ke Andi 50rb bayar minggu depan', DebtKind.utang, 'Andi', 50000);
      check('kasih Dodi 100rb nanti dibalikin', DebtKind.piutang, 'Dodi', 100000);
      check('saya kasih pinjaman ke Tono 250rb', DebtKind.piutang, 'Tono', 250000);
      check('kasbon ke bos 500rb', DebtKind.utang, 'Bos', 500000);
      check('Andi udah balikin uangku 200rb', DebtKind.piutang, 'Andi', 200000, payment: true);
      check('saya lunasin utang ke Andi', DebtKind.utang, 'Andi', null, payment: true);
      check('utangnya Rina udah dicicil 100rb', DebtKind.piutang, 'Rina', 100000, payment: true);
    });

    test('nama mirip dicocokkan ke nama yang sudah ada', () {
      expect(DebtParser.closestName('Andy', ['Andi', 'Budi']), 'Andi');
      expect(DebtParser.closestName('Pak Joko', ['Joko']), isNull);
      expect(DebtParser.closestName('Joko', ['Pak Joko']), isNull);
      expect(DebtParser.closestName('budi', ['Budi']), 'Budi');
      expect(DebtParser.closestName('Zaki', ['Andi']), isNull);
    });

    test('transaksi biasa tidak dianggap utang', () {
      expect(DebtParser.parse('makan siang 25rb'), isNull);
      expect(DebtParser.parse('bayar listrik 300rb'), isNull);
      expect(DebtParser.parse('isi bensin 50rb'), isNull);
    });
  });

  test('bayar utang dari yang paling lama, kelebihan tidak dipakai', () {
    final list = [
      Debt(id: '1', person: 'Budi', kind: DebtKind.utang, amount: 50000, date: DateTime(2026, 12, 1)),
      Debt(id: '2', person: 'budi', kind: DebtKind.utang, amount: 30000, date: DateTime(2026, 12, 5)),
      Debt(id: '3', person: 'Budi', kind: DebtKind.piutang, amount: 10000, date: DateTime(2026, 12, 1)),
    ];
    final r = buildDebtPayment(list, 'BUDI', DebtKind.utang, 100000,
        at: DateTime(2026, 12, 10));
    expect(r.used, 80000);
    expect(r.txns, isEmpty); // tanpa rekening: hanya ditandai
    expect(r.debts.where((d) => d.kind == DebtKind.utang).every((d) => d.settled), true);
    expect(r.debts.firstWhere((d) => d.id == '3').paid, 0);
    final g = groupDebts(r.debts, DebtKind.utang);
    expect(g.length, 1);
    expect(g.first.settled, true);
    expect(Debt.fromJson(list.first.toJson())!.amount, 50000);
  });

  group('Cicilan lewat rekening', () {
    final at = DateTime(2026, 12, 10, 9);
    final bca = Account(id: 'bca', name: 'BCA', icon: 'bank', opening: 1000000, updatedAt: at);
    Debt debt(DebtKind k) => Debt(
        id: 'd1', person: 'Budi', kind: k, amount: 500000, date: DateTime(2026, 12, 1));

    test('aku mencicil: saldo rekening berkurang, sisa utang turun', () {
      final a = buildDebtPayment([debt(DebtKind.utang)], 'Budi', DebtKind.utang, 200000,
          accountId: 'bca', at: at);
      final b = buildDebtPayment(a.debts, 'Budi', DebtKind.utang, 300000,
          accountId: 'bca', at: at.add(const Duration(days: 5)));
      final txns = [...a.txns, ...b.txns];
      expect(a.debts.single.remaining, 300000);
      expect(a.txns.single.type, TxType.expense);
      expect(a.txns.single.note, 'Cicilan utang ke Budi');
      expect(b.debts.single.settled, true);
      expect(b.txns.single.note, 'Pelunasan utang ke Budi');
      expect({for (final t in txns) t.id}.length, 2);
      expect(computeBalances([bca], txns)['bca'], 500000);
    });

    test('orang membayar ke aku: saldo bertambah', () {
      final r = buildDebtPayment([debt(DebtKind.piutang)], 'budi', DebtKind.piutang, 150000,
          accountId: 'bca', at: at);
      expect(r.txns.single.type, TxType.income);
      expect(computeBalances([bca], r.txns)['bca'], 1150000);
      expect(r.debts.single.remaining, 350000);
    });

    test('transaksi dihapus atau diubah: sisa utang ikut menyesuaikan', () {
      final r = buildDebtPayment([debt(DebtKind.utang)], 'Budi', DebtKind.utang, 200000,
          accountId: 'bca', at: at);
      final saved = Debt.listFromJson([for (final d in r.debts) d.toJson()]);
      expect(attachDebtPayments(saved, r.txns).single.remaining, 300000);
      expect(attachDebtPayments(saved, const []).single.remaining, 500000);
      expect(
          attachDebtPayments(saved, [r.txns.single.copyWith(amount: 50000)]).single.remaining,
          450000);
    });

    test('hitungan tertinggal dari HP lain tidak menimpa pembayaran lama', () {
      final a = buildDebtPayment([debt(DebtKind.utang)], 'Budi', DebtKind.utang, 100000,
          accountId: 'bca', at: at);
      final b = buildDebtPayment([debt(DebtKind.utang)], 'Budi', DebtKind.utang, 100000,
          accountId: 'bca', at: at, usedIds: {a.txns.single.id});
      expect(b.txns.single.id, isNot(a.txns.single.id));
      expect(attachDebtPayments(b.debts, [...a.txns, ...b.txns]).single.paid, 200000);
    });

    test('data lama (hanya jumlah dibayar) tetap terbaca', () {
      final d = Debt.fromJson({'id': 'x', 'p': 'Budi', 'k': 'utang', 'a': 100000, 'pd': 40000})!;
      expect(d.remaining, 60000);
    });
  });

  test('rekening di kalimat pembayaran', () {
    const acc = [('1', 'BCA'), ('2', 'GoPay')];
    for (final (text, person, id) in [
      ('bayar utang ke Budi 50rb pakai BCA', 'Budi', '1'),
      ('pakai BCA bayar utang ke Budi 50rb', 'Budi', '1'),
      ('Rina bayar utang 50rb ke GoPay', 'Rina', '2'),
      ('bayar utang ke Budi 50rb', 'Budi', null),
    ]) {
      final d = DebtParser.parseWithAccounts(text, acc)!;
      expect(d.person, person, reason: text);
      expect(d.accountId, id, reason: text);
      expect(d.amount, 50000, reason: text);
      expect(d.payment, true, reason: text);
    }
  });

  test('rekening di kalimat utang baru', () {
    const acc = [('1', 'BCA'), ('2', 'GoPay'), ('3', 'Mama'), ('4', 'Krom')];
    for (final (text, kind, person, id) in [
      ('andi utang dengan saya 50.000 bca', DebtKind.piutang, 'Andi', '1'),
      ('Andi utang ke saya 50 ribu dari BCA', DebtKind.piutang, 'Andi', '1'),
      ('BCA Andi pinjam 50 ribu', DebtKind.piutang, 'Andi', '1'),
      ('pinjemin Dodi 50rb pakai gopay', DebtKind.piutang, 'Dodi', '2'),
      ('andi utang sama saya 50 ribu chrome', DebtKind.piutang, 'Andi', '4'),
      ('saya utang ke Budi 50 ribu masuk ke BCA', DebtKind.utang, 'Budi', '1'),
      ('aku pinjam ke Budi 50 ribu gopay', DebtKind.utang, 'Budi', '2'),
      ('andi utang ke saya 50 ribu cash', DebtKind.piutang, 'Andi', '__tunai'),
      ('andi utang ke saya 50 ribu', DebtKind.piutang, 'Andi', null),
      ('utang mama 50 ribu', DebtKind.utang, 'Mama', null),
      ('pinjam ke BCA 50 ribu', DebtKind.utang, 'Bca', null),
    ]) {
      final d = DebtParser.parseWithAccounts(text, acc)!;
      expect(d.payment, false, reason: text);
      expect(d.kind, kind, reason: text);
      expect(d.person, person, reason: text);
      expect(d.accountId, id, reason: text);
      expect(d.amount, 50000, reason: text);
      expect(d.noCash, false, reason: text);
    }
    expect(DebtParser.parseWithAccounts('ditalangin Bima makan 75rb', acc)!.noCash, true);
  });

  group('Utang baru lewat rekening', () {
    final at = DateTime(2026, 12, 10, 9);
    final bca = Account(id: 'bca', name: 'BCA', opening: 1000000, updatedAt: at);
    Debt debt(DebtKind k) =>
        Debt(id: 'd1', person: 'Andi', kind: k, amount: 50000, date: at);

    test('orang berutang: saldo berkurang, kembali saat dibayar', () {
      final o = buildDebtOrigin(debt(DebtKind.piutang), 'bca', at);
      expect(o.type, TxType.expense);
      expect(o.note, 'Dipinjam Andi');
      expect(computeBalances([bca], [o])['bca'], 950000);
      final list = attachDebtPayments([debt(DebtKind.piutang)], [o]);
      expect(list.single.origin!.id, o.id);
      expect(list.single.remaining, 50000);
      final pay = buildDebtPayment(list, 'Andi', DebtKind.piutang, 50000,
          accountId: 'bca', at: at);
      expect(computeBalances([bca], [o, ...pay.txns])['bca'], 1000000);
      expect(pay.debts.single.settled, true);
    });

    test('aku berutang: saldo bertambah', () {
      final o = buildDebtOrigin(debt(DebtKind.utang), 'bca', at);
      expect(o.type, TxType.income);
      expect(computeBalances([bca], [o])['bca'], 1050000);
    });

    test('transaksi asal diubah atau dihapus', () {
      final d = debt(DebtKind.piutang);
      final o = buildDebtOrigin(d, 'bca', at);
      expect(attachDebtPayments([d], [o.copyWith(amount: 70000)]).single.remaining, 70000);
      final gone = attachDebtPayments([d], const []).single;
      expect(gone.origin, isNull);
      expect(gone.remaining, 50000);
    });
  });

  test('utang piutang mengubah saldo, tidak dihitung sebagai masuk/keluar', () {
    final at = DateTime(2026, 12, 3, 12);
    Txn tx(String id, int a, String cat, TxType t, DateTime d) => Txn(
        id: id, type: t, amount: a, category: cat, occurredAt: d, updatedAt: d, accountId: 'bca');
    final lent = buildDebtOrigin(
        Debt(id: 'd1', person: 'Andi', kind: DebtKind.piutang, amount: 500000, date: at), 'bca', at);
    final owed = buildDebtOrigin(
        Debt(id: 'd2', person: 'Budi', kind: DebtKind.utang, amount: 200000, date: at), 'bca', at);
    final paid = buildDebtPayment(
        [Debt(id: 'd2', person: 'Budi', kind: DebtKind.utang, amount: 200000, date: at)],
        'Budi', DebtKind.utang, 200000, accountId: 'bca', at: DateTime(2026, 12, 4, 8)).txns;
    final txns = [
      tx('g', 1000000, 'gaji', TxType.income, DateTime(2026, 12, 1, 9)),
      tx('m', 50000, 'makan', TxType.expense, at),
      lent, owed, ...paid,
    ];
    final bca = Account(id: 'bca', name: 'BCA', updatedAt: at);
    final ins = Insights(txns, const AppSettings(),
        now: DateTime(2026, 12, 4, 10), balances: computeBalances([bca], txns));
    expect(ins.monthIncome, 1000000);
    expect(ins.monthExpense, 50000);
    expect(ins.todayExpense, 0);
    expect(ins.money, 450000);
    expect(ins.categoryBreakdown(ins.month).map((c) => c.cat.key), ['makan']);
    final days = ins.auditMonth(DateTime(2026, 12));
    expect(days[2].expense, 50000);
    expect(days[2].loan, -300000);
    expect(days[2].balance, 650000);
    expect(days[2].balance! - days[2].net, days[1].balance);
    expect(days[3].balance, 450000);
    expect(days[3].verdict, isNot(DayVerdict.boros));
    expect(Insights.loanNote([lent, owed]),
        'Utang piutang tidak dihitung: keluar Rp 500.000, masuk Rp 200.000.');
    expect(Insights.loanNote([txns.first]), isNull);
  });

  test('rekap memuat yang sudah lunas', () {
    final at = DateTime(2026, 12, 1);
    Debt d(String id, DebtKind k, int a, int paid) =>
        Debt(id: id, person: id, kind: k, amount: a, manualPaid: paid, date: at);
    final all = [
      d('a', DebtKind.utang, 500000, 150000),
      d('b', DebtKind.utang, 100000, 100000),
      d('c', DebtKind.piutang, 50000, 0),
    ];
    expect(debtTotals(all, DebtKind.utang), (total: 600000, paid: 250000, remaining: 350000));
    expect(debtTotals(all, DebtKind.piutang), (total: 50000, paid: 0, remaining: 50000));
  });

  test('baris database dan server bolak-balik tanpa berubah', () {
    final d = Debt(id: 'x', person: 'Andi', kind: DebtKind.piutang, amount: 50000,
        manualPaid: 10000, payCount: 2, note: 'Bensin', date: DateTime(2026, 12, 5));
    final row = d.toDb(DateTime(2026, 12, 6, 10));
    final remote = Debt.rowToRemote(row);
    expect(remote.containsKey('synced'), false);
    expect(remote['deleted'], false);
    final back = Debt.rowFromRemote(Map<String, dynamic>.from(remote));
    expect(back, {...row, 'synced': 1});
    expect(Debt.fromDb(back).toJson(), d.toJson());
  });

  test('salinan profil mendahulukan yang belum lunas', () {
    final all = [
      for (var i = 0; i < 100; i++)
        Debt(id: '$i', person: 'A', kind: DebtKind.utang, amount: 1000,
            manualPaid: i < 90 ? 1000 : 0, date: DateTime(2026, 1, 1).add(Duration(days: i))),
    ];
    final p = debtsForProfile(all);
    expect(p.length, Debt.profileMax);
    expect(p.take(10).every((d) => !d.settled), true);
    expect(p[10].id, '89');
  });

  test('saldo per hari = saldo kemarin + masuk − keluar', () {
    Txn tx(String id, int a, DateTime at, TxType t) =>
        Txn(id: id, type: t, amount: a, category: 'makan', occurredAt: at, updatedAt: at);
    final ins = Insights([
      tx('g', 1000000, DateTime(2026, 12, 1, 9), TxType.income),
      tx('a', 100000, DateTime(2026, 12, 1, 12), TxType.expense),
      tx('b', 50000, DateTime(2026, 12, 3, 12), TxType.expense),
      tx('c', 20000, DateTime(2026, 12, 3, 13), TxType.income),
    ], const AppSettings(), now: DateTime(2026, 12, 4, 10));
    final days = ins.auditMonth(DateTime(2026, 12));
    expect(days[0].balance, 900000);
    expect(days[1].balance, 900000);
    expect(days[2].balance, 870000);
    expect(days[2].net, -30000);
    expect(days[3].balance, 870000);
    expect(days[4].balance, isNull);
  });

  group('betulkan nominal', () {
    final at = DateTime(2026, 12, 20);
    Debt base(DebtKind k, {int manualPaid = 0}) => Debt(
        id: 'e1', person: 'Andi', kind: k, amount: 50000, manualPaid: manualPaid, date: at);

    test('transaksi asal ikut, jadi saldonya menyesuaikan', () {
      final d = base(DebtKind.piutang);
      final o = buildDebtOrigin(d, 'bca', at).copyWith(synced: true);
      final cur = attachDebtPayments([d], [o]).single;
      final e = editDebt(cur, 500000, 'Servis', at)!;
      expect(e.debt.amount, 500000);
      expect(e.txns.single.id, o.id);
      expect(e.txns.single.amount, 500000);
      expect(e.txns.single.synced, false);
      expect(e.txns.single.note, 'Dipinjam Andi: Servis');
      final a = Account(id: 'bca', name: 'BCA', opening: 1000000, updatedAt: at);
      expect(computeBalances([a], e.txns)['bca'], 500000);
    });

    test('rekening asal bisa diganti, dilepas, dan ditambahkan', () {
      final a = [
        for (final id in ['bca', 'spay'])
          Account(id: id, name: id, opening: 1000000, updatedAt: at),
      ];
      final d = base(DebtKind.piutang);
      final cur = attachDebtPayments([d], [buildDebtOrigin(d, 'spay', at)]).single;
      final moved = editDebt(cur, 50000, '', at, moveAccount: true, accountId: 'bca')!;
      expect(computeBalances(a, moved.txns), {'bca': 950000, 'spay': 1000000});

      final gone = editDebt(cur, 50000, '', at, moveAccount: true)!.txns.single;
      expect(gone.deleted, true);
      expect(gone.synced, false);

      final added = editDebt(d, 70000, '', at, moveAccount: true, accountId: 'bca')!;
      expect(added.txns.single.id, Debt.originId(d.id));
      expect(computeBalances(a, added.txns)['bca'], 930000);
      // Tanpa diminta, rekeningnya tetap.
      expect(editDebt(cur, 60000, '', at)!.txns.single.accountId, 'spay');
    });

    test('keterangan transaksi yang diubah sendiri tidak ditimpa', () {
      final d = base(DebtKind.utang);
      final o = buildDebtOrigin(d, 'bca', at).copyWith(note: 'punyaku');
      final e = editDebt(attachDebtPayments([d], [o]).single, 60000, 'x', at)!;
      expect(e.txns.single.note, 'punyaku');
    });

    test('tidak boleh di bawah yang sudah dibayar', () {
      final d = base(DebtKind.utang, manualPaid: 20000);
      expect(editDebt(d, 19999, '', at), isNull);
      expect(editDebt(d, 0, '', at), isNull);
      expect(editDebt(d, 20000, '', at)!.debt.settled, true);
      expect(editDebt(d, 90000, '', at)!.txns, isEmpty);
    });

    test('pelunasan jadi cicilan bila nominalnya dinaikkan', () {
      final paid = buildDebtPayment([base(DebtKind.utang)], 'Andi', DebtKind.utang, 50000,
          accountId: 'bca', at: at);
      final cur = attachDebtPayments(paid.debts, paid.txns).single;
      expect(cur.settled, true);
      final e = editDebt(cur, 80000, '', at)!;
      expect(e.txns.single.note, startsWith('Cicilan utang'));
      expect(e.debt.remaining, 30000);
    });
  });
}
