import 'dart:convert';
import 'dart:io';

import 'package:dompetku/data/bank_presets.dart';
import 'package:dompetku/data/models.dart';
import 'package:dompetku/services/bank_auto_service.dart';
import 'package:dompetku/services/quick_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Angka terucap', () {
    String n(String s) => SpokenText.normalize(s);
    test('dieja jadi digit', () {
      expect(n('dua puluh lima ribu kopi'), '25000 kopi');
      expect(n('satu setengah juta bayar kos'), '1500000 bayar kos');
      expect(n('setengah juta sepatu'), '500000 sepatu');
      expect(n('seratus dua puluh ribu'), '120000');
      expect(n('seribu lima ratus parkir'), '1500 parkir');
      expect(n('dua belas ribu'), '12000');
      expect(n('dua ratus lima puluh ribu'), '250000');
      expect(n('beli bensin 1 juta 500 ribu'), 'beli bensin 1500000');
      expect(n('kopi 20.000 rupiah'), 'kopi 20.000');
    });
    test('angka biasa tidak diubah', () {
      expect(n('kopi 25rb'), 'kopi 25rb');
      expect(n('makan 500 ribu'), 'makan 500 ribu');
      expect(n('setengah hari'), 'setengah hari');
    });
  });

  group('Beberapa transaksi', () {
    test('dipisah per nominal', () {
      final r = QuickParser.parseMany(
        'makan siang tiga puluh lima ribu terus dapat bonus lima ratus ribu',
      );
      expect(r.length, 2);
      expect(r[0].amount, 35000);
      expect(r[0].type, TxType.expense);
      expect(r[0].category, 'makan');
      expect(r[1].amount, 500000);
      expect(r[1].type, TxType.income);
      expect(r[1].category, 'bonus');
    });
    test('kata "sama" tanpa nominal tidak memecah', () {
      final r = QuickParser.parseMany('makan sama teman 50 ribu');
      expect(r.length, 1);
      expect(r.single.note, 'Makan sama teman');
    });
    test('koma desimal tidak memecah', () {
      final r = QuickParser.parseMany('bayar kos 1,5 juta, kopi 20 ribu');
      expect(r.map((p) => p.amount), [1500000, 20000]);
    });
  });

  group('Admin & bunga', () {
    const cfg = AccountAuto(fee: 14000, rateBp: 250, start: '2026-12-20');
    test('tanggal potong', () {
      expect(BankAutoService.dateIn(2027, 2, 0), DateTime(2027, 2, 28));
      expect(BankAutoService.dateIn(2027, 2, 31), DateTime(2027, 2, 28));
      expect(BankAutoService.dateIn(2027, 1, 15), DateTime(2027, 1, 15));
    });
    test('mulai berlaku, bulan lalu tidak ditagih', () {
      expect(
        BankAutoService.due(
          today: DateTime(2026, 12, 20),
          day: 0,
          start: cfg.start,
        ),
        isEmpty,
      );
      expect(
        BankAutoService.due(
          today: DateTime(2026, 12, 31),
          day: 0,
          start: cfg.start,
        ).map((e) => e.$1),
        ['2026-12'],
      );
      expect(
        BankAutoService.due(
          today: DateTime(2027, 2, 5),
          day: 0,
          start: cfg.start,
        ).map((e) => e.$1),
        ['2026-12', '2027-01'],
      );
      // tanggal 10 di Desember sudah lewat sebelum mulai
      expect(
        BankAutoService.due(
          today: DateTime(2027, 1, 10),
          day: 10,
          start: cfg.start,
        ).map((e) => e.$1),
        ['2027-01'],
      );
    });
    test('bunga bulanan & pajak', () {
      // 6 jt × 2,5% ÷ 12 = 12.500 (tanpa pajak, di bawah 7,5 jt)
      expect(BankAutoService.monthlyInterest(6000000, cfg), 12500);
      // 12 jt × 2,5% ÷ 12 = 25.000 → dipotong 20% = 20.000
      expect(BankAutoService.monthlyInterest(12000000, cfg), 20000);
      expect(
        BankAutoService.monthlyInterest(12000000, cfg.copyWith(tax: false)),
        25000,
      );
      expect(BankAutoService.monthlyInterest(-5000, cfg), 0);
    });
    test('id deterministik per rekening per bulan', () {
      expect(
        BankAutoService.feeId('A@x.com', 'acc', '2027-01'),
        BankAutoService.feeId('a@x.com', 'acc', '2027-01'),
      );
      expect(
        BankAutoService.feeId('a', 'acc', '2027-01'),
        isNot(BankAutoService.interestId('a', 'acc', '2027-01')),
      );
    });
    test('data rusak dari server diabaikan', () {
      final a = AccountAuto.fromJson({
        'f': 99999999,
        'r': -5,
        's': 'x',
        't': 'ya',
      });
      expect(a.fee, AccountAuto.maxFee);
      expect(a.rateBp, 0);
      expect(a.start, '');
      expect(a.tax, true);
      expect(AccountAuto.fromJson('bukan json').active, false);
    });
  });

  group('Tarif bank (assets/bank_rates.json)', () {
    final rates = BankRates.parse(
      File('assets/bank_rates.json').readAsStringSync(),
    )!;
    test('file valid & semua produk terbaca', () {
      final raw = jsonDecode(File('assets/bank_rates.json').readAsStringSync());
      expect(rates.products.length, (raw['products'] as List).length);
      expect(
        rates.products.map((p) => p.id).toSet().length,
        rates.products.length,
      );
      for (final p in rates.products) {
        if (p.verified && p.id != 'ewallet') {
          expect(p.source, startsWith('https://'));
        }
      }
    });
    test('cocok dari nama rekening', () {
      expect(rates.suggest('BCA').first.bank, 'BCA');
      expect(rates.suggest('Mandiri NOW').first.product, 'Tabungan NOW');
      expect(rates.suggest('Krom Boost').first.id, 'krom_boost');
      expect(rates.suggest('BCA').first.feeDay, 1);
      expect(rates.suggest('BSI Wadiah').first.waive, 1000000);
      expect(rates.suggest('Jenius Flexi').first.progressive, true);
      expect(rates.suggest('Deposito Krom').first.deposit, true);
      expect(rates.suggest('GoPay').single.fee, 0);
      expect(rates.suggest('Tabungan rumah'), isEmpty);
    });
    test('data rusak ditolak', () {
      expect(BankRates.parse('{}'), isNull);
      expect(
        BankRates.parse(
          '{"version":1,"products":[{"id":"x","bank":"X","fee":-1}]}',
        ),
        isNull,
      );
      expect(BankRates.parse('bukan json'), isNull);
    });
  });

  group('Bunga bertingkat, pajak gabungan, deposito', () {
    test('progresif: tiap bagian saldo dapat bunganya sendiri (Jenius)', () {
      const a = AccountAuto(
        progressive: true,
        tiers: [(0, 0), (5000000, 250), (15000000, 275)],
      );
      // 20 jt: 5 jt × 0% + 10 jt × 2,5% + 5 jt × 2,75% = 387.500 / tahun
      expect(a.yearlyInterest(20000000), closeTo(387500, 0.01));
      // tanpa progresif: seluruh 20 jt × 2,75%
      expect(
        a.copyWith(progressive: false).yearlyInterest(20000000),
        closeTo(550000, 0.01),
      );
    });
    test('tingkat bunga menurut saldo', () {
      const a = AccountAuto(tiers: [(0, 0), (10000000, 1)]);
      expect(a.rateFor(9999999), 0);
      expect(a.rateFor(10000000), 1);
    });
    test('pajak dihitung dari total saldo di bank yang sama', () {
      const a = AccountAuto(rateBp: 600, bank: 'Krom');
      // saldo kantong 5 jt (di bawah 7,5 jt) tapi total Krom 20 jt -> kena pajak
      final r = BankAutoService.interest(5000000, a, bankBalance: 20000000);
      expect(r.gross, 25000);
      expect(r.tax, 5000);
      expect(r.net, 20000);
      expect(BankAutoService.interest(5000000, a, bankBalance: 7000000).tax, 0);
    });
    test('bulan pertama dihitung sebagian', () {
      const a = AccountAuto(rateBp: 1200);
      expect(BankAutoService.interest(1000000, a, fraction: 0.5).gross, 5000);
    });
    test('deposito: bunga tiap jatuh tempo, bukan di bulan penempatan', () {
      final due = BankAutoService.due(
        today: DateTime(2027, 3, 25),
        day: 20,
        start: '2026-12-20',
        every: 3,
      );
      expect(due.map((e) => e.$1), ['2027-03']);
      expect(
        BankAutoService.due(
          today: DateTime(2027, 1, 25),
          day: 20,
          start: '2026-12-20',
          afterStart: true,
        ).map((e) => e.$1),
        ['2027-01'],
      );
      // 100 jt × 8% × 3/12 = 2 jt kotor, pajak 400 rb
      const d = AccountAuto(rateBp: 800, deposit: true, every: 3);
      expect(BankAutoService.interest(100000000, d).net, 1600000);
    });
  });
}
