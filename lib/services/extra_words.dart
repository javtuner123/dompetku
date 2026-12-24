import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/env.dart';
import '../data/models.dart';
import 'quick_parser.dart';

/// Kata tambahan untuk kamus, dari assets/words.json di GitHub. Menambah kata
/// di sana tidak perlu update aplikasi.
///
/// Hanya mengunduh daftar kata. Kalimat user tidak pernah dikirim ke mana pun.
class ExtraWords {
  final Map<String, List<String>> expense;
  final Map<String, List<String>> income;

  /// Salah dengar -> yang dimaksud.
  final Map<String, String> heard;

  const ExtraWords({
    this.expense = const {},
    this.income = const {},
    this.heard = const {},
  });

  static const maxWords = 5000;
  static final _ok = RegExp(r"^[a-z0-9][a-z0-9 .&'-]{1,38}[a-z0-9]$");

  /// Yang salah tulis dilewati satu per satu, supaya satu kekeliruan tidak
  /// mematikan seluruh daftar. null bila filenya sendiri rusak.
  static ExtraWords? parse(String raw) {
    try {
      final o = jsonDecode(raw);
      if (o is! Map) return null;
      var n = 0;
      String? word(Object? v) {
        if (v is! String) return null;
        final w = v.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
        return _ok.hasMatch(w) && RegExp('[a-z]').hasMatch(w) && n++ < maxWords
            ? w
            : null;
      }

      Map<String, List<String>> words(Object? m, List<Category> cats) {
        final out = <String, List<String>>{};
        if (m is! Map) return out;
        m.forEach((k, v) {
          final name = '$k'.toLowerCase().trim();
          final key = cats
              .where((c) => c.key == name || c.name.toLowerCase() == name)
              .firstOrNull
              ?.key;
          if (key == null || v is! List) return;
          final l = {for (final x in v) ?word(x)};
          if (l.isNotEmpty) (out[key] ??= []).addAll(l);
        });
        return out;
      }

      final heard = <String, String>{};
      if (o['salah_dengar'] case final Map m) {
        m.forEach((k, v) {
          final a = word(k), b = word(v);
          if (a != null && b != null) heard[a] = b;
        });
        // "kopi" -> "kopi susu" akan berulang tiap kali kalimatnya dibaca.
        final keys = heard.isEmpty ? null : SpokenText.wordsRe(heard.keys);
        heard.removeWhere((_, b) => keys!.hasMatch(b));
      }
      return ExtraWords(
        expense: words(o['pengeluaran'], expenseCategories),
        income: words(o['pemasukan'], incomeCategories),
        heard: heard,
      );
    } catch (_) {
      return null;
    }
  }

  /// Dibaca pop-up widget (QuickInputActivity.kt).
  String encode() => jsonEncode({'e': expense, 'i': income, 'h': heard});

  static ExtraWords current = const ExtraWords();
  static String? _loaded;

  static const _cacheKey = 'words_v1';
  static const _atKey = 'words_at';
  static const _asset = 'assets/words.json';

  static String? get url => Env.hasUpdateRepo
      ? 'https://raw.githubusercontent.com/${Env.updateRepo}/main/$_asset'
      : null;

  /// Pasang unduhan terakhir, atau bawaan aplikasi.
  static Future<void> load() async {
    ExtraWords? w;
    try {
      final p = await SharedPreferences.getInstance();
      await p.reload(); // bisa baru diunduh proses latar
      final cached = p.getString(_cacheKey);
      if (cached != null && cached == _loaded) return;
      _loaded = cached;
      if (cached != null) w = parse(cached);
      w ??= parse(await rootBundle.loadString(_asset));
    } catch (_) {}
    use(w ?? const ExtraWords());
  }

  static void use(ExtraWords w) {
    current = w;
    QuickParser.extend(w.expense, w.income);
    SpokenText.heard = w.heard;
  }

  /// Unduh ulang paling sering seminggu sekali, atau sekarang juga bila
  /// [force]. true bila ada kata baru.
  static Future<bool> refreshIfStale({bool force = false}) async {
    final u = url;
    if (u == null) return false;
    try {
      final p = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final age = now - (p.getInt(_atKey) ?? 0);
      // Jam HP pernah terlalu maju: jangan menunggu sampai tanggal itu.
      if (!force && age >= 0 && age < const Duration(days: 7).inMilliseconds) return false;
      final res = await http.get(Uri.parse(u)).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200 || res.bodyBytes.length > 256 * 1024) return false;
      final body = utf8.decode(res.bodyBytes);
      if (parse(body) == null) return false; // rusak: pakai yang lama
      await p.setInt(_atKey, now);
      if (p.getString(_cacheKey) == body) return false;
      await p.setString(_cacheKey, body);
      await load();
      return true;
    } catch (_) {
      return false;
    }
  }
}
