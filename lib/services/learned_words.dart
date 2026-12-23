import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/categories.dart';
import '../data/models.dart';
import 'quick_parser.dart';

/// Satu ingatan: kata-kata dari catatan dan kategori pilihan user.
class LearnedWord {
  final String key; // kata dipisah spasi, mis. "gacoan level"
  final String category;

  /// User juga membetulkan jenisnya (pengeluaran/pemasukan).
  final bool fixType;

  /// Memuat kata yang sudah dikenal kamus ("kopi susu"): hanya berlaku bila
  /// semua katanya muncul, dan boleh mengalahkan kamus.
  final bool strong;

  const LearnedWord(this.key, this.category,
      {this.fixType = false, this.strong = false});

  TxType get type => categoryOf(category).type;
  List<String> get words => key.split(' ');
}

/// Belajar dari koreksi kategori: catatan sederhana kata -> kategori, tanpa
/// AI. Disimpan di HP ini saja, tidak ikut sinkron, dan hilang saat keluar akun.
class LearnedWords {
  static const prefsKey = 'learned_words';
  static const maxItems = 200;

  /// Urut dari yang paling lama ke yang terbaru.
  static List<LearnedWord> items = const [];

  static const _skip = {
    'nya', 'sebesar', 'seharga', 'pagi', 'siang', 'sore', 'malam', 'kemarin',
    'besok', 'bulan', 'minggu', 'tahun', 'rumah', 'toko', 'tempat', 'dekat',
    'depan', 'belakang', 'via', 'pake', 'lewat', 'dan', 'terus', 'trus', 'lalu',
    'bareng', 'bersama', 'aja', 'saja', 'dong', 'ya', 'deh', 'nih', 'sih',
    'lagi', 'satu', 'dibagi', 'kali', 'porsi', 'bungkus', 'gelas', 'buah',
    'orang', 'transfer', 'tf', 'trf', 'kirim', 'kepada', 'pada', 'biar',
    'karena', 'sebelum', 'sesudah', 'sampai', 'tidak', 'nggak', 'gak', 'bukan',
  };
  static final Set<String> _verbs = {
    for (final v in [...QuickParser.expenseVerbs.keys, ...QuickParser.incomeVerbs])
      if (!v.contains(' ')) v,
  };

  /// Kata bermakna dari catatan (maks. 4), atau kosong bila tidak ada.
  static String keyOf(String note) {
    final all = [
      for (final m in RegExp(r'[a-z]+').allMatches(note.toLowerCase())) m[0]!,
    ];
    final out = <String>[];
    for (final (i, w) in all.indexed) {
      if (w.length < 3 ||
          _skip.contains(w) ||
          _verbs.contains(w) ||
          QuickParser.notNames.contains(w) ||
          out.contains(w)) {
        continue;
      }
      // "makan sama Budi": Budi teman makan, bukan jenis belanjaannya.
      if (i > 0 &&
          const {'sama', 'dengan', 'bareng'}.contains(all[i - 1]) &&
          !QuickParser.isKeyword(w)) {
        continue;
      }
      out.add(w);
      if (out.length == 4) break;
    }
    return out.join(' ');
  }

  /// Nama kategori buatan user dikenali tanpa perlu dikoreksi dulu.
  static List<LearnedWord> get _named => [
        for (final c in Categories.custom)
          if (!c.hidden)
            if ([
              for (final m in RegExp(r'[a-z]+').allMatches(c.name.toLowerCase())) m[0]!,
            ] case final words when words.isNotEmpty)
              LearnedWord(words.join(' '), c.key, strong: true),
      ];

  /// Ingatan yang cocok dengan kalimat. [known]: kamus mengenali sesuatu di
  /// kalimat ini, jadi ingatan yang lemah mengalah.
  static LearnedWord? find(String lower, {required bool known}) {
    final all = [..._named, ...items];
    if (all.isEmpty) return null;
    final said = {
      for (final m in RegExp(r'[a-z]+').allMatches(lower)) m[0]!,
    };
    LearnedWord? best;
    var bestHits = 0;
    for (final e in all) {
      final words = e.words;
      final hits =
          words.where((w) => said.contains(w) || said.contains('${w}nya')).length;
      final ok = e.strong
          ? hits == words.length
          : !known && hits > 0 && hits * 2 >= words.length;
      if (ok && hits >= bestHits) {
        best = e;
        bestHits = hits;
      }
    }
    return best;
  }

  /// Ingat bahwa [note] masuk [category]. Mengembalikan ingatan barunya, atau
  /// null bila tidak ada yang perlu diingat.
  /// [said]: kalimat lengkapnya ("Makan molen") bila [note] sudah diringkas.
  static Future<LearnedWord?> learn(String note, TxType type, String category,
      {String? said}) async {
    if (!isValidCategory(category, type)) return null;
    final text = (said ?? '').trim().isEmpty ? note : said!.trim();
    final key = keyOf(text);
    if (key.isEmpty) return null;
    await load();
    final before = items;
    // Tanpa ingatan untuk kata ini, apakah hasilnya sudah benar?
    items = [for (final e in before) if (e.key != key) e];
    final base = QuickParser.parse(text);
    if (base.category == category && base.type == type) {
      if (items.length != before.length) await _save();
      return null;
    }
    final w = LearnedWord(key, category,
        fixType: base.type != type, strong: QuickParser.hasKeyword(key));
    items = [...items, w];
    if (items.length > maxItems) items = items.sublist(items.length - maxItems);
    await _save();
    return w;
  }

  static Future<void> forget(String key) async {
    await load();
    items = [for (final e in items) if (e.key != key) e];
    await _save();
  }

  static Future<void> clear() async {
    items = const [];
    await (await SharedPreferences.getInstance()).remove(prefsKey);
  }

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    await p.reload(); // pop-up widget menulis dari proses latar
    items = decode(p.getString(prefsKey));
  }

  static Future<void> _save() async =>
      (await SharedPreferences.getInstance()).setString(prefsKey, encode());

  /// Format yang sama dibaca pop-up widget (QuickParser.kt).
  static String encode({bool forWidget = false}) => jsonEncode([
        for (final e in [if (forWidget) ..._named, ...items])
          {'k': e.key, 'c': e.category, 't': e.fixType, 's': e.strong, 'i': e.type == TxType.income},
      ]);

  static List<LearnedWord> decode(String? raw) {
    if (raw == null) return const [];
    try {
      return [
        for (final o in jsonDecode(raw) as List)
          if (o is Map && o['k'] is String && o['c'] is String)
            if ((o['k'] as String).isNotEmpty &&
                (isValidCategory(o['c'] as String, TxType.expense) ||
                    isValidCategory(o['c'] as String, TxType.income)))
              LearnedWord(
                o['k'] as String,
                o['c'] as String,
                fixType: o['t'] == true,
                strong: QuickParser.hasKeyword(o['k'] as String),
              ),
      ];
    } catch (_) {
      return const [];
    }
  }
}
