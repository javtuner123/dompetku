import 'package:dompetku/core/format.dart';
import 'package:dompetku/core/theme.dart';
import 'package:dompetku/data/models.dart';
import 'package:dompetku/services/insights.dart';
import 'package:dompetku/state/app_state.dart';
import 'package:dompetku/ui/category_history.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Txn t(String id, int amount, String cat, DateTime at, [String? acc]) => Txn(
        id: id,
        type: cat == 'gaji' ? TxType.income : TxType.expense,
        amount: amount,
        category: cat,
        note: id,
        occurredAt: at,
        updatedAt: at,
        accountId: acc,
      );
  final txns = [
    t('awal', 10000, 'makan', DateTime(2026, 11, 5), 'bca'),
    t('siang', 20000, 'makan', DateTime(2026, 11, 12, 23, 59), 'tunai'),
    t('bensin', 50000, 'transport', DateTime(2026, 11, 8), 'bca'),
    t('gaji', 900000, 'gaji', DateTime(2026, 11, 8), 'bca'),
    t('pinjam', 70000, 'meminjamkan', DateTime(2026, 11, 9), 'bca'),
    t('lama', 5000, 'makan', DateTime(2026, 1, 1)),
  ];
  final nov = DateTimeRange(start: DateTime(2026, 11, 5), end: DateTime(2026, 11, 12));
  List<String> ids(TxnFilter f) => [for (final t in f.apply(txns)) t.id];

  test('kategori, sumber dana, dan rentang tanggal bisa digabung', () {
    expect(ids(const TxnFilter()).length, 6);
    expect(ids(const TxnFilter(category: 'makan')), ['siang', 'awal', 'lama']);
    expect(ids(TxnFilter(category: 'makan', range: nov)), ['siang', 'awal']);
    expect(ids(TxnFilter(category: 'makan', accountId: 'bca', range: nov)), ['awal']);
    expect(ids(const TxnFilter(accountId: 'tunai')), ['siang']);
    expect(ids(const TxnFilter(category: allIncome)), ['gaji']);
    expect(ids(TxnFilter(category: allSpending, range: nov)),
        ['siang', 'pinjam', 'bensin', 'awal']);
  });

  test('ringkasan', () {
    expect(sumLine(const TxnFilter(category: 'makan').apply(txns)),
        'Keluar Rp 35.000 dari 3 transaksi');
    // utang piutang tidak dihitung, kecuali memang itu yang dipilih
    expect(sumLine(TxnFilter(category: allSpending, range: nov).apply(txns)),
        'Keluar Rp 80.000 dari 4 transaksi');
    expect(sumLine(const TxnFilter(category: 'meminjamkan').apply(txns)),
        'Keluar Rp 70.000 dari 1 transaksi');
    final s = Insights.breakdownOf(TxnFilter(range: nov).apply(txns));
    expect({for (final c in s) c.cat.key: c.amount}, {'transport': 50000, 'makan': 30000});
  });

  test('tulisan rentang', () {
    expect(rangeLabel(DateTime(2026, 11, 5), DateTime(2026, 11, 5)), '5 Nov 2026');
    expect(rangeLabel(DateTime(2026, 11, 5), DateTime(2026, 11, 12)), '5–12 Nov 2026');
    expect(rangeLabel(DateTime(2026, 10, 28), DateTime(2026, 11, 3)), '28 Okt – 3 Nov 2026');
  });

  testWidgets('pilih rentang sendiri dari kalender', (tester) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final st = AppState()..txns = txns;
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: st,
      child: MaterialApp(
          theme: buildTheme(), home: CategoryHistoryScreen(TxnFilter(range: nov))),
    ));
    await tester.tap(find.text('Tanggal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8'));
    await tester.pump();
    expect(find.text('Tampilkan 8 Nov 2026'), findsOneWidget);
    await tester.tap(find.text('11'));
    await tester.pump();
    await tester.tap(find.text('Tampilkan 8–11 Nov 2026'));
    await tester.pumpAndSettle();
    expect(find.text('8–11 Nov 2026'), findsOneWidget);
    expect(find.text('bensin'), findsOneWidget);
    expect(find.text('siang'), findsNothing);
    await tester.tap(find.text('Hapus semua filter'));
    await tester.pumpAndSettle();
    expect(find.text('Semua tanggal'), findsOneWidget);
  });
}
