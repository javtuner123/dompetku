import 'package:dompetku/core/theme.dart';
import 'package:dompetku/data/models.dart';
import 'package:dompetku/data/transfers.dart';
import 'package:dompetku/services/history_search.dart';
import 'package:dompetku/state/app_state.dart';
import 'package:dompetku/ui/search_screen.dart';
import 'package:dompetku/ui/transfers_ui.dart';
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

  Txn t(String id, int amount, String cat, String note, DateTime at,
          [String? acc]) =>
      Txn(
        id: id,
        type: cat == 'gaji' ? TxType.income : TxType.expense,
        amount: amount,
        category: cat,
        note: note,
        occurredAt: at,
        updatedAt: at,
        accountId: acc,
      );
  final txns = [
    t('molen', 10000, 'makan', 'Molen', DateTime(2026, 12, 20, 9), 'gopay'),
    t('kopi', 25000, 'kopi', '', DateTime(2026, 12, 2, 8), 'bca'),
    t('servis', 1200000, 'transport', 'Servis motor', DateTime(2026, 11, 5), 'bca'),
    t('gaji', 7500000, 'gaji', 'Gaji', DateTime(2025, 12, 25), 'bca'),
    t('lepas', 25000, 'lainnya', 'Tanpa rekening', DateTime(2026, 10, 1)),
  ];
  final moves = [
    Transfer(
      id: 'pindah',
      fromId: 'bca',
      toId: 'lama',
      amount: 500000,
      at: DateTime(2026, 12, 10),
      updatedAt: DateTime(2026, 12, 10),
    ),
  ];
  const names = {'bca': 'BCA', 'gopay': 'GoPay', 'lama': 'Jenius'};
  List<String> find_(String q,
          {SearchKind kind = SearchKind.all, String? acc}) =>
      [
        for (final e in HistorySearch(q).run(txns, moves,
            accountName: (id) => names[id] ?? '', kind: kind, accountId: acc))
          e.txn?.id ?? e.transfer!.id,
      ];

  test('kata, kategori, dan rekening', () {
    expect(find_('molen'), ['molen']);
    expect(find_('MOL'), ['molen']);
    expect(find_('kopi pakai bca'), ['kopi']);
    expect(find_('gopay'), ['molen']);
    expect(find_('molen bca'), isEmpty);
    expect(find_('jenius'), ['pindah']);
  });
  test('nominal dalam berbagai tulisan', () {
    for (final q in ['25.000', '25000', '25 ribu', '25rb', 'Rp 25.000', 'rp25.000', 'Rp25rb']) {
      expect(find_(q), ['kopi', 'lepas'], reason: q);
    }
    for (final q in ['1,2 juta', '1.200.000', '1.2jt']) {
      expect(find_(q), ['servis'], reason: q);
    }
    expect(find_('kopi 25 ribu'), ['kopi']);
  });
  test('bulan dan tahun', () {
    expect(find_('november'), ['servis']);
    expect(find_('desember 2026'), ['molen', 'pindah', 'kopi']);
  });
  test('jenis dan rekening', () {
    expect(find_('', kind: SearchKind.income), ['gaji']);
    expect(find_('', kind: SearchKind.transfer), ['pindah']);
    expect(find_('', acc: 'bca'), ['pindah', 'kopi', 'servis', 'gaji']);
    expect(find_('', acc: 'lama'), ['pindah']);
    expect(find_('').length, 6);
  });

  AppState state() {
    final now = DateTime.now();
    final st = AppState();
    st.accounts = [
      for (final (id, n) in [('bca', 'BCA'), ('gopay', 'GoPay')])
        Account(id: id, name: n, opening: 1000000, updatedAt: now),
    ];
    st.balances = {for (final a in st.accounts) a.id: a.opening};
    st.accountNames = names;
    st.txns = txns;
    st.transfers = [
      Transfer(id: 'x', fromId: 'bca', toId: 'gopay', amount: 50000, at: now, updatedAt: now),
      ...moves,
    ];
    return st;
  }

  Future<void> show(WidgetTester t, Widget home, {double scale = 1}) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider.value(
      value: state(),
      child: MaterialApp(
        theme: buildTheme(),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: w!,
        ),
        home: home,
      ),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('mengetik menyaring hasil dan keyboard tetap terbuka', (t) async {
    await show(t, const SearchScreen(), scale: 1.3);
    expect(t.testTextInput.isVisible, isTrue);
    final before = t.state(find.byType(EditableText));
    await t.enterText(find.byType(TextField), 'molen');
    await t.pumpAndSettle();
    expect(identical(t.state(find.byType(EditableText)), before), isTrue);
    expect(find.text('1 catatan'), findsOneWidget);
    expect(find.text('Molen'), findsOneWidget);
    expect(find.text('Makan · GoPay · 09:00'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'zzzz');
    await t.pumpAndSettle();
    expect(find.text('Tidak ketemu'), findsOneWidget);
    expect(t.testTextInput.isVisible, isTrue);
  });

  testWidgets('rincian pindah saldo menunjukkan saldo setelah dibatalkan', (t) async {
    await show(t, const TransfersScreen(), scale: 1.3);
    await t.tap(find.text('BCA ke GoPay'));
    await t.pumpAndSettle();
    expect(find.text('Rp 1.050.000'), findsOneWidget);
    expect(find.text('Rp 950.000'), findsOneWidget);
    expect(find.text('Batalkan pindah saldo'), findsOneWidget);
  });

  testWidgets('rekening yang sudah dihapus: tidak bisa dibatalkan', (t) async {
    await show(t, const TransfersScreen());
    await t.tap(find.text('BCA ke Jenius'));
    await t.pumpAndSettle();
    expect(find.text('Batalkan pindah saldo'), findsNothing);
    expect(find.textContaining('sudah dihapus'), findsOneWidget);
  });
}
