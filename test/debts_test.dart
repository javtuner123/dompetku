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
    final (out, used) = applyDebtPayment(list, 'BUDI', DebtKind.utang, 100000);
    expect(used, 80000);
    expect(out.where((d) => d.kind == DebtKind.utang).every((d) => d.settled), true);
    expect(out.firstWhere((d) => d.id == '3').paid, 0);
    final g = groupDebts(out, DebtKind.utang);
    expect(g.length, 1);
    expect(g.first.settled, true);
    expect(Debt.fromJson(list.first.toJson())!.amount, 50000);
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
}
