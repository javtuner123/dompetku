import 'package:dompetku/data/models.dart';
import 'package:dompetku/services/quick_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void expectParse(String input,
      {int? amount, TxType? type, String? category, String? note,
      TxType def = TxType.expense}) {
    final r = QuickParser.parse(input, defaultType: def);
    if (amount != null) expect(r.amount, amount, reason: input);
    if (type != null) expect(r.type, type, reason: input);
    if (category != null) expect(r.category, category, reason: input);
    if (note != null) expect(r.note, note, reason: input);
  }

  test('contoh dari user', () {
    expectParse('Isi bensin 500 rb',
        amount: 500000, type: TxType.expense, category: 'transport', note: 'Isi bensin');
  });

  test('berbagai format nominal', () {
    expectParse('kopi 25rb', amount: 25000, category: 'kopi');
    expectParse('makan siang 35.000', amount: 35000, category: 'makan');
    expectParse('makan 25000', amount: 25000);
    expectParse('bayar kos 1,5jt', amount: 1500000, category: 'tagihan');
    expectParse('cicilan 2.5 juta', amount: 2500000, category: 'tagihan');
    expectParse('ojol 15k', amount: 15000, category: 'transport');
    expectParse('Rp 12.500 parkir', amount: 12500, category: 'transport', note: 'Parkir');
    expectParse('belanja 1.250rb', amount: 1250000, category: 'belanja');
    expectParse('beli 2 kopi 50rb', amount: 50000, category: 'kopi');
  });

  test('pemasukan terdeteksi otomatis', () {
    expectParse('gaji desember 8jt',
        amount: 8000000, type: TxType.income, category: 'gaji', note: 'Gaji desember');
    expectParse('dapat transfer 200rb', type: TxType.income, category: 'masuk_lain');
    expectParse('+ jual barang 300rb', type: TxType.income, amount: 300000);
    expectParse('bonus akhir tahun 2jt', type: TxType.income, category: 'bonus');
  });

  test('kata kerja memberi mengalahkan kata benda pemasukan', () {
    expectParse('bonus kasih orang 200rb',
        type: TxType.expense, category: 'keluarga', amount: 200000);
    expectParse('traktir teman 150rb', type: TxType.expense, category: 'makan');
    expectParse('bayar listrik 300rb', type: TxType.expense, category: 'tagihan');
    expectParse('dapat bonus 500rb', type: TxType.income, category: 'bonus');
    expectParse('dikasih ibu 100rb', type: TxType.income, category: 'masuk_lain');
    expectParse('ditraktir makan', type: TxType.income);
  });

  test('kategori tersedia untuk kedua jenis (pilihan manual)', () {
    final r = QuickParser.parse('bonus kasih orang 200rb');
    expect(r.categoryFor(TxType.income), 'bonus');
    expect(r.categoryFor(TxType.expense), 'keluarga');
  });

  test('tab default diikuti kecuali ada kata kunci', () {
    expectParse('isi bensin 20rb',
        def: TxType.income, type: TxType.expense, category: 'transport');
    expectParse('dari teman 50rb',
        def: TxType.income, type: TxType.income, category: 'masuk_lain');
    expectParse('sesuatu 10rb', def: TxType.expense, type: TxType.expense);
  });

  test('tidak dikenali -> lainnya, nominal kosong -> null', () {
    expectParse('sesuatu 10rb', category: 'lainnya', amount: 10000);
    expect(QuickParser.parse('isi bensin').amount, isNull);
  });

  test('kendaraan masuk transport', () {
    expectParse('service kendaraan 350rb', category: 'transport', amount: 350000);
    expectParse('servis mobil 1,2jt', category: 'transport');
    expectParse('ganti aki motor 450rb', category: 'transport');
    expectParse('bayar pajak motor 280rb', type: TxType.expense, category: 'transport');
    expectParse('pajak penghasilan 100rb', category: 'tagihan');
  });

  test('nama rekening dikenali & dibuang dari catatan', () {
    const acc = [('a1', 'BCA'), ('a2', 'GoPay'), ('a3', 'Bank Jago')];
    var r = QuickParser.parse('kopi 25rb gopay', accounts: acc);
    expect(r.accountId, 'a2');
    expect(r.note, 'Kopi');
    expect(r.category, 'kopi');
    r = QuickParser.parse('bayar listrik 300rb pakai bank jago', accounts: acc);
    expect(r.accountId, 'a3');
    expect(r.note, 'Bayar listrik');
    r = QuickParser.parse('gaji 8jt ke bca', accounts: acc);
    expect(r.accountId, 'a1');
    expect(r.type, TxType.income);
    r = QuickParser.parse('makan 20rb', accounts: acc);
    expect(r.accountId, isNull);
  });

  test('kata dalam kata lain tidak tertipu', () {
    // "tol" tidak boleh cocok di "tolong"; "ban" tidak cocok di "bantu"
    expectParse('tolong bantu 10rb', category: 'lainnya');
  });
}
