import 'package:dompetku/data/items.dart';
import 'package:dompetku/data/models.dart';
import 'package:dompetku/data/settings_store.dart';
import 'package:dompetku/services/learned_words.dart';
import 'package:dompetku/services/quick_parser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_items.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LearnedWords.items = const [];
    Items.store = MemoryItems();
  });

  String cat(String s) => QuickParser.parse(s).category;
  Future<LearnedWord?> teach(String note, String category,
          [TxType type = TxType.expense]) =>
      LearnedWords.learn(note, type, category);

  test('kata baru diingat setelah dikoreksi', () async {
    expect(cat('mbokjum 15 ribu'), 'lainnya');
    expect((await teach('Mbokjum', 'makan'))!.key, 'mbokjum');
    expect(cat('mbokjum 15 ribu'), 'makan');
    expect(cat('mbokjumnya 20 ribu pakai bca'), 'makan');
    expect(cat('kopi 20 ribu'), 'kopi');
  });

  test('kata baru tidak mengalahkan kamus', () async {
    await teach('Mall', 'belanja');
    expect(cat('mall 100 ribu'), 'belanja');
    expect(cat('nonton di mall 50 ribu'), 'hiburan');
  });

  test('koreksi atas tebakan kamus hanya untuk kata yang sama', () async {
    await teach('Kopi susu', 'makan');
    expect(cat('kopi susu 20 ribu'), 'makan');
    expect(cat('kopi 20 ribu'), 'kopi');
  });

  test('jenis ikut dibetulkan', () async {
    await teach('Endorse', 'freelance', TxType.income);
    final r = QuickParser.parse('endorse 500 ribu');
    expect((r.type, r.category), (TxType.income, 'freelance'));
  });

  test('nama teman dan kata umum tidak diingat', () async {
    expect((await teach('Mbokjum sama Budi', 'makan'))!.key, 'mbokjum');
    expect(await teach('Bayar', 'tagihan'), isNull);
    expect(await teach('', 'makan'), isNull);
    expect(await teach('Cicilan Budi', 'bayar_utang'), isNull);
  });

  test('koreksi terakhir menang, kembali ke tebakan asli = lupakan', () async {
    await teach('Mbokjum', 'makan');
    await teach('Mbokjum', 'hiburan');
    expect(LearnedWords.items.length, 1);
    expect(cat('mbokjum 15 ribu'), 'hiburan');
    await teach('Kopi susu', 'makan');
    expect(await teach('Kopi susu', 'kopi'), isNull);
    expect(LearnedWords.items.map((e) => e.key), ['mbokjum']);
  });

  test('tersimpan dan bisa dilupakan', () async {
    await teach('Mbokjum', 'makan');
    await teach('Mall', 'belanja');
    LearnedWords.items = const [];
    await LearnedWords.load();
    expect(LearnedWords.items.length, 2);
    await LearnedWords.forget('mall');
    expect(LearnedWords.items.single.key, 'mbokjum');
    await LearnedWords.clear();
    await LearnedWords.load();
    expect(LearnedWords.items, isEmpty);
    expect(await SettingsStore.profileDirty(), true);
  });

  test('data rusak diabaikan, jumlah tidak dibatasi', () async {
    expect(LearnedWords.decode([{'k': 5}, {'k': 'x', 'c': 'tidakada'}]), isEmpty);
    for (var i = 0; i < 300; i++) {
      final k = 'kata${String.fromCharCodes([97 + i ~/ 26, 97 + i % 26])}';
      await Items.store.put(Item(Item.word, k, {'c': 'makan', 't': false}));
    }
    await teach('Mbokjum', 'makan');
    expect(LearnedWords.items.length, 301);
    expect(LearnedWords.items.last.key, 'mbokjum');
  });
}
