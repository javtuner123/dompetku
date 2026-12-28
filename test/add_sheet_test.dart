import 'package:dompetku/core/theme.dart';
import 'package:dompetku/data/debts.dart';
import 'package:dompetku/data/goals.dart';
import 'package:dompetku/data/models.dart';
import 'package:dompetku/data/obligations.dart';
import 'package:dompetku/data/settings_store.dart';
import 'package:dompetku/state/app_state.dart';
import 'package:dompetku/ui/accounts.dart';
import 'package:dompetku/ui/add_sheet.dart';
import 'package:dompetku/ui/debts_ui.dart';
import 'package:dompetku/ui/goals_ui.dart';
import 'package:dompetku/ui/obligations_ui.dart';
import 'package:dompetku/ui/voice_sheets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kenyamanan mengetik: keyboard tidak boleh tutup-buka, tebakan harus
/// kelihatan, dan pertanyaan cicilan baru muncul setelah selesai.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  AppState state({bool cash = true}) {
    final now = DateTime.now();
    final st = AppState();
    st.accounts = [
      for (final (id, n) in [
        ('bca', 'BCA'),
        ('krom', 'Krom'),
        ('dana', 'DANA'),
        if (cash) ('tunai', 'Tunai'),
      ])
        Account(id: id, name: n, icon: 'bank', opening: 1000000, updatedAt: now),
    ];
    st.settings = AppSettings(
      goals: [Goal(id: 'g', name: 'Liburan', icon: 'house', target: 5000000)],
      obligations: [
        Obligation(
          id: 'o',
          name: 'Cicilan Motor',
          amount: 750000,
          dueDay: 5,
          start: '${now.year}-${now.month.toString().padLeft(2, '0')}',
        ),
      ],
    );
    st.obligations =
        ObligationSummary.of(st.settings.obligations, const []);
    st.balances = {for (final a in st.accounts) a.id: a.opening};
    return st;
  }

  Future<void> open(WidgetTester t, AppState st,
      Future<void> Function(BuildContext) show) async {
    t.view.physicalSize = const Size(390, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider.value(
      value: st,
      child: MaterialApp(
        theme: buildTheme(),
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(onPressed: () => show(c), child: const Text('buka')),
          ),
        ),
      ),
    ));
    await t.tap(find.text('buka'));
    await t.pumpAndSettle();
  }

  final quick = find.byType(TextField).first;

  /// Ketik huruf demi huruf seperti orang; keyboard harus tetap terbuka.
  Future<void> typeSteady(WidgetTester t, Finder field, String text) async {
    await t.ensureVisible(field);
    await t.tap(field);
    await t.pumpAndSettle();
    final editable = find.descendant(of: field, matching: find.byType(EditableText));
    final before = t.state(editable);
    t.testTextInput.log.clear();
    for (var i = 1; i <= text.length; i++) {
      t.testTextInput.enterText(text.substring(0, i));
      await t.pump();
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(identical(t.state(editable), before), isTrue,
        reason: 'kolom dibuat ulang saat mengetik "$text"');
    expect(
      t.testTextInput.log.map((c) => c.method).where(
          (m) => m == 'TextInput.hide' || m == 'TextInput.clearClient'),
      isEmpty,
      reason: 'keyboard ditutup saat mengetik "$text"',
    );
    expect(t.testTextInput.isVisible, isTrue);
  }

  for (final s in [
    'makan molen 10 ribu',
    'bayar cicilan motor 750 ribu',
    'kopi 20 ribu terus parkir 5 ribu',
    'pindah dana dari BCA ke Krom 500 ribu',
    'Budi pinjam 100 ribu',
  ]) {
    testWidgets('keyboard tetap terbuka: $s', (t) async {
      t.view.viewInsets = const FakeViewPadding(bottom: 300);
      await open(t, state(), (c) => showAddSheet(c));
      await typeSteady(t, quick, s);
      expect(t.takeException(), isNull); // muat di layar walau ada keyboard
    });
  }

  testWidgets('tinggi form tetap selagi mengetik satu catatan', (t) async {
    await open(t, state(), (c) => showAddSheet(c));
    await t.tap(quick);
    await t.pumpAndSettle();
    final heights = <double>{};
    const s = 'bayar cicilan motor 750 ribu';
    for (var i = 1; i <= s.length; i++) {
      t.testTextInput.enterText(s.substring(0, i));
      await t.pump();
      heights.add(t.getTopLeft(quick).dy);
    }
    expect(heights.length, 1);
  });

  testWidgets('kategori terpilih kelihatan, keterangan ringkas', (t) async {
    await open(t, state(), (c) => showAddSheet(c));
    await t.enterText(quick, 'seminar 50 ribu');
    await t.pumpAndSettle();
    final chip = t.getRect(find.text('Pendidikan'));
    expect(chip.left >= 0 && chip.right <= 390, isTrue, reason: '$chip');
    await t.enterText(quick, 'makan molen 10 ribu');
    await t.pumpAndSettle();
    expect(t.getRect(find.text('Makan')).left, greaterThanOrEqualTo(0));
    expect(find.widgetWithText(TextField, 'Molen'), findsOneWidget);
  });

  testWidgets('keterangan & nominal yang diubah sendiri tidak ditimpa', (t) async {
    await open(t, state(), (c) => showAddSheet(c));
    await t.enterText(quick, 'makan molen');
    await t.enterText(find.byType(TextField).last, 'Molen keju');
    await t.enterText(quick, 'makan molen 10 ribu');
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Molen keju'), findsOneWidget);
  });

  testWidgets('cicilan baru ditanya setelah Simpan', (t) async {
    await open(t, state(), (c) => showAddSheet(c));
    await t.enterText(quick, 'cicilan motor 750 ribu');
    await t.pumpAndSettle();
    expect(find.text('Selesaikan Cicilan Motor?'), findsNothing);
    await t.tap(find.text('Cek lalu simpan'));
    await t.pumpAndSettle();
    expect(find.text('Selesaikan Cicilan Motor?'), findsOneWidget);
    await t.tap(find.text('Ya, bayar Cicilan Motor'));
    await t.pumpAndSettle();
    expect(find.textContaining('Selesaikan'), findsNothing);
    expect(find.textContaining('Cicilan Motor'), findsWidgets);
  });

  testWidgets('cicilan tanpa nama: pilih yang mana', (t) async {
    await open(t, state(), (c) => showAddSheet(c, heard: 'bayar cicilan'));
    expect(find.text('Bayar cicilan yang mana?'), findsOneWidget);
    await t.tap(find.text('Bukan, catat sebagai pengeluaran biasa'));
    await t.pumpAndSettle();
    expect(find.text('Simpan'), findsOneWidget); // kembali ke form biasa
  });

  testWidgets('cash tanpa rekening tunai ditawarkan, dengan rekening dipilih', (t) async {
    await open(t, state(cash: false), (c) => showAddSheet(c));
    await t.enterText(quick, 'kopi 20 ribu cash');
    await t.pumpAndSettle();
    expect(find.text('Tunai (baru)'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Kopi'), findsOneWidget);
  });

  testWidgets('pindah dana lewat suara: rekening asal dan tujuan terisi', (t) async {
    final st = state();
    await open(t, st, (c) => showAddSheet(c, heard: 'pindah dana dari BCA ke chrome 500 ribu'));
    expect(find.text('Pindahkan Rp 500.000 dari BCA ke Krom?'), findsOneWidget);
    expect(find.text('Rp 1.500.000'), findsOneWidget); // Krom bertambah
    expect(st.balances['bca'], 1000000); // belum berubah sebelum disetujui
    expect(find.widgetWithText(TextField, '500.000'), findsOneWidget);
    expect(find.descendant(of: find.byType(AccountField).first, matching: find.text('BCA')), findsOneWidget);
    expect(find.descendant(of: find.byType(AccountField).last, matching: find.text('Krom')), findsOneWidget);
    await t.ensureVisible(find.text('Batal'));
    await t.tap(find.text('Batal'));
    await t.pumpAndSettle();
    expect(find.text('Ya, pindahkan'), findsNothing);
    expect(st.balances['bca'], 1000000);
  });

  final forms = <String, Future<void> Function(BuildContext)>{
    'utang': (c) => showDebtEditor(c),
    'utang dari suara': (c) => showDebtEditor(c, heard: 'x', person: 'Budi', payment: true),
    'rekening': (c) => showAccountEditor(c),
    'target': (c) => showGoalEditor(c),
    'pindah saldo': (c) => showTransferSheet(c, fromId: 'bca', toId: 'krom'),
    'nabung': (c) => showGoalDepositSheet(c),
    'cicilan': (c) => showObligationEditor(c),
  };
  forms.forEach((name, show) {
    testWidgets('keyboard tetap terbuka di form $name', (t) async {
      await open(t, state(), show);
      final n = find.byType(TextField).evaluate().length;
      expect(n, greaterThan(0));
      for (var i = 0; i < n; i++) {
        final f = find.byType(TextField).at(i);
        final number = t.widget<TextField>(f).keyboardType != TextInputType.text;
        await typeSteady(t, f, number ? '1250' : 'BCA Budi');
      }
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('utang tanpa menyebut rekening: harus dipilih dulu', (t) async {
    final st = state();
    await open(t, st, (c) => showDebtEditor(c,
        kind: DebtKind.piutang, person: 'Andi', amount: 50000));
    expect(find.text('Pilih dulu'), findsOneWidget);
    expect(find.text('BCA'), findsNothing);
    final save = find.text('Simpan, Andi berutang ke aku');
    await t.ensureVisible(save);
    await t.tap(save);
    await t.pumpAndSettle();
    expect(save, findsOneWidget); // belum tersimpan

    await t.ensureVisible(find.text('Pilih dulu'));
    await t.tap(find.text('Pilih dulu'));
    await t.pumpAndSettle();
    await t.tap(find.text('Krom').last);
    await t.pumpAndSettle();
    expect(find.text('Pilih dulu'), findsNothing);
    expect(find.text('Rp 950.000'), findsOneWidget);
  });

  testWidgets('ubah catatan: rekening yang salah bisa diganti', (t) async {
    final st = state();
    final d = Debt(id: 'e', person: 'Andi', kind: DebtKind.piutang, amount: 50000,
        date: DateTime(2026, 12, 26));
    st.balances = {...st.balances, 'krom': 950000};
    await open(t, st, (c) => showDebtEdit(c,
        attachDebtPayments([d], [buildDebtOrigin(d, 'krom', d.date)]).single));
    await t.tap(find.text('Krom'));
    await t.pumpAndSettle();
    await t.tap(find.text('BCA').last);
    await t.pumpAndSettle();
    expect(find.text('Rp 950.000 jadi '), findsOneWidget); // Krom kembali
    expect(find.text('Rp 1.000.000 jadi '), findsOneWidget); // BCA berkurang
    expect(t.takeException(), isNull);
  });

  testWidgets('utang baru: rekening dan saldo sesudahnya terlihat', (t) async {
    final st = state();
    await open(t, st, (c) => showDebtEditor(c,
        kind: DebtKind.piutang, person: 'Andi', amount: 50000,
        accountId: 'bca', heard: 'andi utang dengan saya 50.000 bca'));
    expect(find.text('Uangnya dari rekening'), findsOneWidget);
    expect(find.text('Rp 950.000'), findsOneWidget);
    expect(find.text('Simpan, Andi berutang ke aku'), findsOneWidget);
    // Arahnya dibalik: uang masuk, saldo bertambah.
    await t.tap(find.text('Aku berutang'));
    await t.pumpAndSettle();
    expect(find.text('Uangnya masuk ke rekening'), findsOneWidget);
    expect(find.text('Rp 1.050.000'), findsOneWidget);
  });
}
