import 'dart:convert';

import 'package:dompetku/core/theme.dart';
import 'package:dompetku/data/categories.dart';
import 'package:dompetku/data/items.dart';
import 'package:dompetku/data/models.dart';
import 'package:dompetku/data/settings_store.dart';
import 'package:dompetku/data/sync_service.dart';
import 'package:dompetku/services/learned_words.dart';
import 'package:dompetku/services/quick_parser.dart';
import 'package:dompetku/state/app_state.dart';
import 'package:dompetku/ui/accounts.dart';
import 'package:dompetku/ui/categories_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_items.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Items.store = MemoryItems();
    Categories.custom = const [];
    LearnedWords.items = [];
  });
  tearDown(() => Categories.custom = const []);

  Category add(String name, [TxType type = TxType.expense]) {
    final (list, c) = Categories.added(name, 'pet', type);
    Categories.custom = list;
    return c;
  }

  test('ditawarkan sebelum Lainnya, dan kuncinya muat di server', () {
    final c = add('Makanan  kucing');
    expect(c.name, 'Makanan kucing');
    expect(c.key, 'ue_makanan_kucing');
    final l = Categories.of(TxType.expense);
    expect(l[l.length - 2].key, c.key);
    expect(l.last.key, 'lainnya');
    expect(Categories.of(TxType.income).any((x) => x.key == c.key), false);
    expect(isValidCategory(c.key, TxType.expense), true);
    expect(categoryOf(c.key).name, 'Makanan kucing');
    expect(add('W' * Categories.maxName).key.length, lessThanOrEqualTo(40));
  });

  test('nama yang sama dikenali, nama tanpa huruf latin tetap dapat kunci unik', () {
    add('Skincare');
    expect(Categories.named(' skincare ', TxType.expense)?.name, 'Skincare');
    expect(Categories.named('makan', TxType.expense), isNotNull);
    expect(add('猫').key, isNot(add('犬').key));
  });

  test('kategori dari HP lain tetap terbaca', () {
    expect(categoryOf('ue_makanan_kucing').name, 'Makanan kucing');
    expect(categoryOf('ui_jualan').type, TxType.income);
    expect(categoryOf('entah').key, 'lainnya');
  });

  test('tersimpan dan ikut profil akun', () async {
    final c = add('Laundry');
    await Items.store.put(Item(Item.category, c.key, Categories.toJson([c]).first));
    Categories.custom = const [];
    final s = await SettingsStore.load();
    expect(s.categories.single.name, 'Laundry');
    expect(Categories.custom.single.key, c.key);
    final json = jsonDecode(jsonEncode(s.toProfile())) as Map<String, dynamic>;
    // Masuk di HP baru saat server belum punya tabelnya: ambil dari profil.
    Items.store = MemoryItems();
    expect((await SettingsStore.load()).categories, isEmpty);
    await Items.store.importOld(Items.fromLists(null, null, json['categories']));
    expect((await SettingsStore.load()).categories.single.iconKey, 'pet');
  });

  test('data rusak dibuang, bukan membuat aplikasi gagal', () {
    expect(Categories.fromJson('x'), isEmpty);
    expect(Categories.fromJson([1, {'k': 'makan', 'n': 'Palsu'}, {'k': 'ue_a', 'n': ' '}]), isEmpty);
    expect(Categories.fromJson([{'k': 'ue_a', 'n': 'A', 'i': 'zzz', 'h': 'zzz'}]).single.iconKey, 'lainnya');
  });

  test('dihapus lalu dibuat lagi memakai kunci yang sama', () {
    final c = add('Laundry');
    Categories.custom = [c.copyWith(hidden: true)];
    expect(Categories.of(TxType.expense).any((x) => x.key == c.key), false);
    expect(categoryOf(c.key).name, 'Laundry');
    expect(add('laundry').key, c.key);
    expect(Categories.custom.length, 1);
  });

  test('namanya dikenali dari kalimat, juga dikirim ke widget', () {
    final c = add('Makanan kucing'), j = add('Jualan', TxType.income);
    final r = QuickParser.parse('makanan kucing 50 ribu');
    expect((r.category, r.amount, r.type), (c.key, 50000, TxType.expense));
    expect(QuickParser.parse('jualan 200 ribu').category, j.key);
    expect(QuickParser.parse('makan siang 20 ribu').category, 'makan');
    expect(LearnedWords.encode(forWidget: true), contains(c.key));
    expect(LearnedWords.encode(), isNot(contains(c.key)));
  });

  test('batas halaman sinkron memakai waktu dan id', () {
    expect(SyncService.pageAfter('2026-12-23T10:00:00+00:00', 'abc'),
        'synced_at.gt."2026-12-23T10:00:00+00:00",'
        'and(synced_at.eq."2026-12-23T10:00:00+00:00",id.gt."abc")');
    expect(SyncService.pageAfter('t', r'kata:a "b\c'), endsWith(r'id.gt."kata:a \"b\\c")'));
  });

  Future<void> show(WidgetTester t, Widget w, [AppState? st]) => t.pumpWidget(
        ChangeNotifierProvider.value(
          value: st ?? AppState(),
          child: MaterialApp(theme: buildTheme(), home: Scaffold(body: w)),
        ),
      );

  testWidgets('nama yang sudah ada tidak bisa disimpan', (t) async {
    t.view.physicalSize = const Size(400, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await show(t, Builder(
        builder: (c) => TextButton(
            onPressed: () => showCategoryEditor(c), child: const Text('buka'))));
    await t.tap(find.text('buka'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'makan');
    await t.pump();
    expect(find.textContaining('sudah ada'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Skincare');
    await t.pumpAndSettle();
    expect(find.textContaining('sudah ada'), findsNothing);
  });

  testWidgets('pilihan rekening tanpa "Tanpa rekening"', (t) async {
    final st = AppState()
      ..accounts = [
        for (final n in ['BCA', 'Krom']) Account(id: n, name: n, updatedAt: DateTime(2026)),
      ];
    await show(t, AccountPicker(selected: 'BCA', onChanged: (_) {}), st);
    expect(find.text('BCA'), findsOneWidget);
    expect(find.text('Krom'), findsOneWidget);
    expect(find.text('Tanpa rekening'), findsNothing);
  });
}
