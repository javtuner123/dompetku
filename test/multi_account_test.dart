import 'package:dompetku/data/models.dart';
import 'package:dompetku/services/quick_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const accounts = [
    ('bca', 'BCA'),
    ('mdr', 'Bank Mandiri'),
    ('gp', 'GoPay'),
    ('cash', 'Dompet Tunai'),
  ];
  List<(int?, String?, String)> run(String s) => [
        for (final p in QuickParser.parseMany(s, accounts: accounts))
          (p.amount, p.accountId, p.category),
      ];

  test('dua transaksi, rekening beda, dengan koma', () {
    final r = run('sarapan 10rb bca, makan siang 20 rb mandiri');
    expect(r.map((x) => (x.$1, x.$2)), [(10000, 'bca'), (20000, 'mdr')]);
    expect(r.every((x) => x.$3 == 'makan'), true);
  });

  test('hasil suara tanpa koma', () {
    expect(run('sarapan 10rb bca makan siang 20 rb mandiri').map((x) => (x.$1, x.$2)),
        [(10000, 'bca'), (20000, 'mdr')]);
    expect(run('sarapan sepuluh ribu pakai bca makan siang dua puluh ribu pake mandiri')
            .map((x) => (x.$1, x.$2)),
        [(10000, 'bca'), (20000, 'mdr')]);
    expect(run('bensin 50rb go pay parkir 5rb tunai kopi 25rb').map((x) => (x.$1, x.$2)),
        [(50000, 'gp'), (5000, 'cash'), (25000, null)]);
  });

  test('rekening disebut di depan', () {
    expect(run('bca sarapan 10rb mandiri makan siang 20rb').map((x) => (x.$1, x.$2)),
        [(10000, 'bca'), (20000, 'mdr')]);
  });

  test('satu transaksi tetap satu', () {
    final r = QuickParser.parseMany('beli sepatu 1,5 juta pakai bank mandiri', accounts: accounts);
    expect(r.length, 1);
    expect(r.first.amount, 1500000);
    expect(r.first.accountId, 'mdr');
    expect(r.first.type, TxType.expense);
  });

  test('kata umum tidak dianggap rekening', () {
    final r = QuickParser.parse('isi saldo tabungan 100rb', accounts: accounts);
    expect(r.accountId, isNull);
  });
}
