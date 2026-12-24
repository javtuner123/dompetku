import 'dart:convert';
import 'dart:io';

import 'package:dompetku/data/models.dart';
import 'package:dompetku/services/extra_words.dart';
import 'package:dompetku/services/quick_parser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() => ExtraWords.use(const ExtraWords()));

  void use(Map<String, Object?> o) => ExtraWords.use(ExtraWords.parse(jsonEncode(o))!);
  String cat(String s) => QuickParser.parse(s).category;

  test('file bawaan sah, dan semua kategorinya dikenal', () {
    final raw = File('assets/words.json').readAsStringSync();
    expect(ExtraWords.parse(raw), isNotNull);
    // Isi satu kata di tiap kategori: tidak boleh ada nama yang salah tulis.
    final o = jsonDecode(raw) as Map<String, dynamic>;
    for (final part in ['pengeluaran', 'pemasukan']) {
      final m = o[part] as Map<String, dynamic>;
      final w = ExtraWords.parse(jsonEncode({
        part: {for (final k in m.keys) k: ['contoh']},
      }))!;
      expect((part == 'pengeluaran' ? w.expense : w.income).length, m.length);
    }
  });

  test('kata baru langsung dikenali, kata lama tetap', () {
    expect(cat('mbokjum 15 ribu'), 'lainnya');
    use({
      'pengeluaran': {'Makan': ['Mbokjum', 'warung bu tejo'], 'kopi': ['kenanganku']},
      'pemasukan': {'Freelance': ['endorsean']},
    });
    expect(cat('mbokjum 15 ribu'), 'makan');
    expect(cat('warung bu tejo 20 ribu'), 'makan');
    expect(cat('kenanganku 25 ribu'), 'kopi');
    final r = QuickParser.parse('endorsean 500 ribu');
    expect((r.type, r.category), (TxType.income, 'freelance'));
    expect(cat('bensin 20 ribu'), 'transport');
    ExtraWords.use(const ExtraWords());
    expect(cat('mbokjum 15 ribu'), 'lainnya');
  });

  test('kata bawaan bisa dipindah kategori', () {
    expect(cat('bensin 20 ribu'), 'transport');
    use({'pengeluaran': {'Tagihan': ['bensin']}});
    expect(cat('bensin 20 ribu'), 'tagihan');
  });

  test('salah dengar diperbaiki, tidak berulang', () {
    use({
      'salah_dengar': {'gojeg': 'gojek', 'kopi': 'kopi susu', 'nasi gurem': 'nasi goreng'},
    });
    expect(SpokenText.normalize('Gojeg 20 ribu'), 'gojek 20 ribu');
    expect(cat('nasi gurem 15 ribu'), 'makan');
    expect(SpokenText.normalize('gojegan 5 ribu'), 'gojegan 5 ribu');
    expect(ExtraWords.current.heard.containsKey('kopi'), false);
    for (final p in QuickParser.parseMany('gojeg 20 ribu terus nasi gurem 15 ribu')) {
      expect(p.note.toLowerCase(), anyOf('gojek', 'nasi goreng'));
    }
  });

  test('salah tulis dilewati, file rusak ditolak', () {
    expect(ExtraWords.parse('{rusak'), isNull);
    expect(ExtraWords.parse('[]'), isNull);
    final w = ExtraWords.parse(jsonEncode({
      'pengeluaran': {'Mkan': ['x y z'], 'Makan': ['ab', 5, '123', '(a+)+', 'seblak'], 'Kopi': 'x'},
      'salah_dengar': ['x'],
    }))!;
    expect(w.expense, {'makan': ['seblak']});
    expect(w.heard, isEmpty);
  });

  test('unduhan terakhir dipakai saat aplikasi dibuka', () async {
    SharedPreferences.setMockInitialValues({
      'words_v1': jsonEncode({'pengeluaran': {'Makan': ['mbokjum']}}),
    });
    await ExtraWords.load();
    expect(cat('mbokjum 15 ribu'), 'makan');
    expect(jsonDecode(ExtraWords.current.encode()), {
      'e': {'makan': ['mbokjum']}, 'i': {}, 'h': {}, //
    });
  });
}
