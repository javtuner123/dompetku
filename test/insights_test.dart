import 'package:dompetku/core/format.dart';
import 'package:dompetku/data/models.dart';
import 'package:dompetku/data/settings_store.dart';
import 'package:dompetku/services/insights.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Txn tx(TxType type, int amount, DateTime at, [String cat = 'makan']) => Txn(
      id: '${at.microsecondsSinceEpoch}-$amount-$cat',
      type: type,
      amount: amount,
      category: cat,
      occurredAt: at,
      updatedAt: at,
    );

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));
  final now = DateTime(2026, 12, 11, 20); // hari ke-11 dari 31

  test('sisa uang & batas aman harian dari budget', () {
    final data = [
      tx(TxType.income, 10000000, DateTime(2026, 12, 1), 'gaji'),
      tx(TxType.expense, 1000000, DateTime(2026, 12, 5)),
      tx(TxType.expense, 100000, DateTime(2026, 12, 11, 9)),
    ];
    final ins = Insights(data, const AppSettings(monthlyBudget: 6200000), now: now);
    expect(ins.monthExpense, 1100000);
    expect(ins.spendable, 5100000); // budget - pengeluaran
    // (6.2jt - 1jt sebelum hari ini) / 21 hari tersisa
    expect(ins.safeDaily, (5200000 / 21).floor());
    expect(ins.todayExpense, 100000);
    expect(ins.daysLeft, 21);
  });

  test('tanpa budget: batas dari pemasukan', () {
    final data = [tx(TxType.income, 3100000, DateTime(2026, 12, 1), 'gaji')];
    final ins = Insights(data, const AppSettings(), now: now);
    expect(ins.spendable, 3100000);
    expect(ins.safeDaily, (3100000 / 21).floor());
  });

  test('audit: vonis hemat/boros & anomali', () {
    final data = [
      for (var d = 1; d <= 8; d++) tx(TxType.expense, 50000, DateTime(2026, 12, d, 12)),
      tx(TxType.expense, 900000, DateTime(2026, 12, 9, 12)),
    ];
    final ins = Insights(data, const AppSettings(monthlyBudget: 3100000), now: now);
    final days = ins.auditMonth(monthStart(now));
    expect(days[0].verdict, DayVerdict.hemat); // 50rb vs 100rb/hari
    expect(days[8].verdict, DayVerdict.boros);
    expect(days[8].anomaly, isTrue);
    expect(days[9].verdict, DayVerdict.none);
  });

  test('rekomendasi: peringatan saat sudah lewat budget', () {
    final data = [
      tx(TxType.income, 2000000, DateTime(2026, 12, 1), 'gaji'),
      tx(TxType.expense, 2500000, DateTime(2026, 12, 3)),
    ];
    final ins = Insights(data, const AppSettings(), now: now);
    expect(ins.safeDaily, 0);
    expect(ins.recommendations().any((a) => a.tone == Tone.bad), isTrue);
  });

  test('rekomendasi: alokasi sisa uang memprioritaskan dana darurat', () {
    final data = [
      tx(TxType.income, 10000000, DateTime(2026, 12, 1), 'gaji'),
      tx(TxType.expense, 1100000, DateTime(2026, 12, 5)),
    ];
    final ins = Insights(data, const AppSettings(), now: now);
    expect(ins.recommendations().any((a) => a.title.contains('dana darurat')), isTrue);
  });

  test('nominal tampil eksak; ringkas hanya untuk sumbu grafik', () {
    expect(rpShort(1250000), 'Rp 1.250.000');
    expect(rpShort(1361500), 'Rp 1.361.500');
    expect(rpShort(-261000), '-Rp 261.000');
    expect(rpAxis(1250000), 'Rp 1,3jt');
    expect(rpAxis(45000), 'Rp 45rb');
    expect(rpAxis(900), 'Rp 900');
  });
}
