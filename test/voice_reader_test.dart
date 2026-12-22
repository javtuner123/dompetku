import 'package:dompetku/data/models.dart';
import 'package:dompetku/services/voice_reader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const ctx = VoiceContext(
    accounts: [('bca', 'BCA'), ('gp', 'GoPay'), ('cash', 'Dompet Tunai')],
    defaultAccountId: 'bca',
    goals: [('lib', 'Liburan Jepang'), ('lap', 'Beli Laptop')],
    shared: [('bali', 'Trip Bali')],
    obligations: [('mtr', 'Cicilan Motor'), ('nf', 'Netflix'), ('kos', 'Kos')],
  );
  final now = DateTime(2026, 12, 22, 14); // Selasa
  List<VoiceItem> read(String s, [VoiceContext c = ctx]) =>
      VoiceReader.read(s, c, now: now);
  VoiceItem one(String s, [VoiceContext c = ctx]) {
    final r = read(s, c);
    expect(r.length, 1, reason: s);
    return r.single;
  }

  void txn(String s, int amount, String category,
      {TxType type = TxType.expense, String? note, String? acc}) {
    final v = one(s);
    expect(v.kind, VoiceKind.txn, reason: s);
    expect(v.txn.amount, amount, reason: s);
    expect(v.txn.type, type, reason: s);
    expect(v.txn.category, category, reason: s);
    if (note != null) expect(v.txn.note, note, reason: s);
    if (acc != null) expect(v.txn.accountId, acc, reason: s);
  }

  void target(String s, VoiceKind kind, String? id, int? amount, {String? from}) {
    final v = one(s);
    expect((v.kind, v.targetId, v.amount, v.fromId), (kind, id, amount, from), reason: s);
  }

  void move(String s, String? from, String? to, int amount) {
    final v = one(s);
    expect((v.kind, v.fromId, v.toId, v.amount),
        (VoiceKind.transfer, from, to, amount), reason: s);
  }

  test('tanggal', () {
    final days = {
      'kemarin makan siang 25 ribu': DateTime(2026, 12, 21),
      'dua hari lalu belanja 300 ribu': DateTime(2026, 12, 20),
      'kemarin lusa kopi 20 ribu': DateTime(2026, 12, 20),
      'seminggu yang lalu servis motor 200 ribu': DateTime(2026, 12, 15),
      'semalam nonton 50 ribu': DateTime(2026, 12, 21),
      'hari senin isi bensin 50 ribu': DateTime(2026, 12, 21),
      'jumat lalu parkir 5 ribu': DateTime(2026, 12, 18),
      'tanggal 5 bayar listrik 200 ribu': DateTime(2026, 12, 5),
      'tanggal lima dua puluh lima ribu kopi': DateTime(2026, 12, 5),
      'tanggal 28 bayar pdam 90 ribu': DateTime(2026, 11, 28),
      '3 desember makan 40 ribu': DateTime(2026, 12, 3),
      '30 desember makan 40 ribu': DateTime(2025, 12, 30),
      'kopi 20 ribu': null,
    };
    days.forEach((s, d) => expect(one(s).txn.date, d, reason: s));
    expect(one('kemarin makan siang 25 ribu').txn.note, 'Makan siang');
    expect(one('tanggal lima dua puluh lima ribu kopi').amount, 25000);
  });

  test('tanggal ikut ke transaksi berikutnya', () {
    final r = read('kemarin kopi 20 ribu terus parkir 5 ribu');
    expect(r.map((v) => v.txn.date), everyElement(DateTime(2026, 12, 21)));
    final s = read('kemarin kopi 20 ribu terus hari ini parkir 5 ribu');
    expect(s.last.txn.date, DateTime(2026, 12, 22));
  });

  test('nominal sehari-hari', () {
    txn('goceng parkir', 5000, 'transport', note: 'Parkir');
    txn('ceban parkir', 10000, 'transport');
    txn('gopek buat pengamen', 500, 'keluarga');
    txn('beli 3 kopi 20 ribuan', 20000, 'kopi');
    txn('sejuta dua ratus buat servis motor', 1200000, 'transport');
    txn('tiket pesawat 1 juta 200', 1200000, 'transport');
    txn('satu juta dua ratus lima puluh ribu belanja', 1250000, 'belanja');
    txn('dua juta setengah beli laptop', 2500000, 'belanja');
    txn('beli dua dua puluh ribu kopi', 20000, 'kopi');
    txn('makan 150 ribu dibagi tiga', 50000, 'makan');
    txn('beli 2 kopi masing-masing 20 ribu', 40000, 'kopi');
    txn('makan berdua 100 ribu', 100000, 'makan');
  });

  test('ralat ucapan', () {
    txn('eh kopi 20 ribu eh bukan 25 ribu', 25000, 'kopi', note: 'Kopi');
    txn('kopi eh salah teh 10 ribu', 10000, 'kopi', note: 'Teh');
    txn('bukan 20 ribu tapi 25 ribu makan', 25000, 'makan');
    expect(read('kopi 20 ribu eh parkir 5 ribu').length, 2);
  });

  test('arah uang', () {
    for (final s in [
      'ibu transfer 200 ribu',
      'budi transfer 200 ribu',
      'uang jajan dari ibu 200 ribu',
      'bos bayar 200 ribu',
      'uang masuk 200 ribu',
    ]) {
      txn(s, 200000, 'masuk_lain', type: TxType.income);
    }
    txn('ibu transfer 200 ribu ke BCA', 200000, 'masuk_lain',
        type: TxType.income, acc: 'bca');
    txn('kasih ibu 100 ribu', 100000, 'keluarga');
    txn('aku transfer ibu 200 ribu', 200000, 'keluarga');
    txn('kakak kasih adik 50 ribu', 50000, 'keluarga');
    txn('beli kado buat ibu 150 ribu', 150000, 'keluarga');
  });

  test('kosakata dan salah dengar', () {
    txn('potong rambut 30 ribu', 30000, 'belanja');
    txn('popok bayi 80 ribu', 80000, 'belanja');
    txn('makanan kucing 50 ribu', 50000, 'belanja');
    txn('warkop 12 ribu', 12000, 'kopi');
    txn('biaya admin 2500', 2500, 'tagihan');
    txn('bengsin 20 ribu', 20000, 'transport');
    txn('parkirannya 5 ribu', 5000, 'transport');
  });

  test('pindah saldo', () {
    move('transfer dari BCA ke GoPay 100 ribu', 'bca', 'gp', 100000);
    move('top up GoPay 50 ribu dari BCA', 'bca', 'gp', 50000);
    move('top up GoPay 50 ribu', 'bca', 'gp', 50000);
    move('tarik tunai 200 ribu dari BCA', 'bca', 'cash', 200000);
    move('ambil uang di atm 300 ribu', 'bca', 'cash', 300000);
    move('setor tunai 500 ribu ke BCA', 'cash', 'bca', 500000);
    final r = read('transfer 100 ribu BCA ke GoPay kopi 20 ribu');
    expect(r.map((v) => (v.kind, v.amount)),
        [(VoiceKind.transfer, 100000), (VoiceKind.txn, 20000)]);
  });

  test('bukan pindah saldo', () {
    txn('transfer ke Budi 100 ribu pakai BCA', 100000, 'lainnya', acc: 'bca');
    txn('transfer ke BCA Budi 100 ribu', 100000, 'lainnya');
    txn('top up game 50 ribu pakai GoPay', 50000, 'hiburan', acc: 'gp');
    txn('isi bensin 50 ribu gopay', 50000, 'transport', acc: 'gp');
  });

  test('tarik tunai tanpa rekening tunai', () {
    final v = one('tarik tunai 200 ribu',
        const VoiceContext(accounts: [('bca', 'BCA')], defaultAccountId: 'bca'));
    expect((v.kind, v.fromId, v.toId, v.needsCash),
        (VoiceKind.transfer, 'bca', null, true));
  });

  test('target dan tabungan bersama', () {
    target('nabung liburan 500 ribu', VoiceKind.goal, 'lib', 500000);
    target('masukin 200 ribu ke tabungan laptop', VoiceKind.goal, 'lap', 200000);
    target('nabung 100 ribu', VoiceKind.goal, null, 100000);
    target('setor tabungan Bali 200 ribu dari GoPay', VoiceKind.shared, 'bali', 200000,
        from: 'gp');
    target('nabung bareng 100 ribu', VoiceKind.shared, 'bali', 100000);
  });

  test('cicilan dan tagihan', () {
    target('bayar cicilan motor 750 ribu', VoiceKind.obligation, 'mtr', 750000);
    target('bayar cicilan motor', VoiceKind.obligation, 'mtr', null);
    target('bayar netflix', VoiceKind.obligation, 'nf', null);
    target('bayar kos 1,5 juta', VoiceKind.obligation, 'kos', 1500000);
    txn('bayar parkir motor 2 ribu', 2000, 'transport');
    txn('servis motor 200 ribu', 200000, 'transport');
  });

  test('utang tetap dikenali', () {
    for (final s in ['Budi bayar utang 50 ribu ke BCA', 'utang mama 50 ribu',
        'Budi pinjam 100 ribu kemarin']) {
      expect(one(s).kind, VoiceKind.debt, reason: s);
    }
    expect(one('utang mama 50 ribu').debt!.person, 'Mama');
  });

  test('tanpa data pendukung, tetap jadi transaksi biasa', () {
    const none = VoiceContext();
    for (final s in ['nabung liburan 500 ribu', 'bayar cicilan motor 750 ribu',
        'tarik tunai 200 ribu', 'transfer dari BCA ke GoPay 100 ribu']) {
      expect(one(s, none).kind, VoiceKind.txn, reason: s);
    }
  });
}
