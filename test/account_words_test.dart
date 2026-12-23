import 'package:dompetku/services/account_words.dart';
import 'package:dompetku/services/quick_parser.dart';
import 'package:dompetku/services/voice_reader.dart';
import 'package:flutter_test/flutter_test.dart';

/// Contoh dari pemakaian sehari-hari yang dulu salah terbaca.
void main() {
  const accs = [
    ('bca', 'BCA'), ('krom', 'Krom'), ('gopay', 'GoPay'), ('dana', 'DANA'), //
    ('sea', 'SeaBank'), ('jago', 'Bank Jago'), ('tunai', 'Tunai'),
  ];
  const ctx = VoiceContext(
    accounts: accs,
    obligations: [('o1', 'Cicilan Motor')],
  );
  VoiceItem one(String s) => VoiceReader.read(s, ctx).single;

  test('"chrome" dan salah dengar lain = rekening yang benar', () {
    for (final (s, id) in [
      ('kopi 20 ribu pakai chrome', 'krom'),
      ('kopi 20 ribu pakai crom', 'krom'),
      ('kopi 20 ribu pakai gope', 'gopay'),
      ('kopi 20 ribu pakai si bank', 'sea'),
      ('kopi 20 ribu pakai jagoan', 'jago'),
    ]) {
      final p = one(s).txn;
      expect((p.accountId, p.note, p.amount), (id, 'Kopi', 20000), reason: s);
    }
    expect(AccountWords.repair('pindah dana dari BCA ke chrome 5 ribu', accs),
        'pindah dana dari BCA ke Krom 5 ribu');
  });

  test('pindah dana A ke B: A berkurang, B bertambah', () {
    for (final (s, from, to) in [
      ('pindah dana dari BCA ke Krom 500 ribu', 'bca', 'krom'),
      ('pindah dana dari bank BCA ke bank krom 500 ribu', 'bca', 'krom'),
      ('pindah dana dari bca ke chrome 500 ribu', 'bca', 'krom'),
      ('pindahkan dana 500 ribu dari krom ke jago', 'krom', 'jago'),
      ('pindah dana 500 ribu dari dana ke gopay', 'dana', 'gopay'),
      ('mutasi dari sea bank ke bank jago 500 ribu', 'sea', 'jago'),
      ('bca ke krom 500 ribu', 'bca', 'krom'),
    ]) {
      final v = one(s);
      expect((v.kind, v.fromId, v.toId, v.amount),
          (VoiceKind.transfer, from, to, 500000), reason: s);
    }
    // Tanpa nominal: tetap pindah saldo, nominal diisi di layar cek.
    final v = one('pindah dana dari bca ke krom');
    expect((v.kind, v.fromId, v.toId, v.amount),
        (VoiceKind.transfer, 'bca', 'krom', null));
  });

  test('"dana" sebagai kata biasa bukan rekening DANA', () {
    for (final s in ['dana darurat 100 ribu', 'dana pensiun 100 ribu']) {
      expect(one(s).txn.accountId, isNull, reason: s);
    }
    expect(one('kopi 20 ribu pakai dana').txn.accountId, 'dana');
  });

  test('cash / tunai masuk rekening tunai, tidak tersisa di keterangan', () {
    for (final s in [
      'kopi 20 ribu cash', 'kopi 20 ribu tunai', 'kopi cash 20 ribu', //
      'kopi 20 ribu bayar cash', 'kopi 20 ribu pakai uang tunai',
      'kopi 20 ribu kes',
    ]) {
      final p = one(s).txn;
      expect((p.accountId, p.note), ('tunai', 'Kopi'), reason: s);
    }
    final p = QuickParser.parse('kopi 20 ribu cash', accounts: const [('bca', 'BCA')]);
    expect((p.newCash, p.accountId, p.note), (true, null, 'Kopi'));
    expect(one('dapat cashback 5 ribu').txn.accountId, isNull);
  });

  test('keterangan tidak mengulang kategori', () {
    for (final (s, cat, note) in [
      ('makan molen', 'makan', 'Molen'),
      ('makan molen 10 ribu', 'makan', 'Molen'),
      ('jajan cilok 5 ribu', 'kopi', 'Cilok'),
      ('beli bensin 50 ribu', 'transport', 'Bensin'),
      ('makan siang 25 ribu', 'makan', 'Makan siang'),
      ('makan 20 ribu', 'makan', 'Makan'),
    ]) {
      final p = one(s).txn;
      expect((p.category, p.note), (cat, note), reason: s);
    }
  });

  test('cicilan: dengan nama, tanpa nama, dan barang cicilan', () {
    expect((one('cicilan motor').kind, one('cicilan motor').targetId),
        (VoiceKind.obligation, 'o1'));
    expect((one('bayar cicilan 500 ribu').kind, one('bayar cicilan').targetId),
        (VoiceKind.obligation, null));
    expect(one('cicil hp 300 ribu').kind, VoiceKind.obligation);
  });
}
