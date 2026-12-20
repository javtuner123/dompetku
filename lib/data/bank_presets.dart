import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/env.dart';
import 'models.dart';

/// Tarif tabungan/deposito sebuah produk bank (dari assets/bank_rates.json,
/// yang juga diunduh dari GitHub supaya bisa diperbarui tanpa APK baru).
class BankPreset {
  final String id;
  final String bank;
  final String product;

  /// Biaya admin per bulan (Rp).
  final int fee;

  /// Bunga bertingkat (saldo minimum, basis poin). Kosong = isi sendiri.
  final List<(int, int)> tiers;
  final bool progressive;

  /// Deposito: bunga per tenor (bulan -> basis poin).
  final bool deposit;
  final Map<int, int> tenors;

  /// Tanggal admin dipotong & bunga masuk (0 = akhir bulan).
  final int feeDay;
  final int payDay;

  /// Admin gratis bila saldo akhir bulan minimal segini (0 = tidak ada).
  final int waive;
  final List<String> match;
  final String? hint;
  final String source;
  final String checked;
  final bool verified;

  /// high / medium / low (kekuatan bukti dari riset).
  final String confidence;

  const BankPreset({
    required this.id,
    required this.bank,
    this.product = '',
    this.fee = 0,
    this.tiers = const [],
    this.progressive = false,
    this.deposit = false,
    this.tenors = const {},
    this.feeDay = 0,
    this.payDay = 0,
    this.waive = 0,
    this.match = const [],
    this.hint,
    this.source = '',
    this.checked = '',
    this.verified = false,
    this.confidence = '',
  });

  String get label => product.isEmpty ? bank : '$bank $product';

  /// Bunga utama untuk ditampilkan (tingkat tertinggi / tenor terpanjang).
  int get headlineBp => deposit
      ? (tenors.isEmpty ? 0 : tenors.values.reduce((a, b) => a > b ? a : b))
      : (tiers.isEmpty
            ? 0
            : tiers.map((t) => t.$2).reduce((a, b) => a > b ? a : b));

  static BankPreset? fromJson(Object? raw) {
    if (raw is! Map) return null;
    String str(Object? v, [int max = 80]) =>
        v is String ? (v.length > max ? v.substring(0, max) : v) : '';
    final id = str(raw['id'], 40);
    final bank = str(raw['bank'], 24);
    if (id.isEmpty || bank.isEmpty) return null;
    final fee = raw['fee'];
    if (fee is! num || fee < 0 || fee > AccountAuto.maxFee) return null;
    final tenors = <int, int>{};
    final t = raw['tenors'];
    if (t is Map) {
      for (final e in t.entries) {
        final m = int.tryParse('${e.key}');
        final bp = e.value;
        if (m != null &&
            m >= 1 &&
            m <= 12 &&
            bp is num &&
            bp >= 0 &&
            bp <= AccountAuto.maxRateBp) {
          tenors[m] = bp.toInt();
        }
      }
    }
    int day(Object? v) => v is num && v >= 0 && v <= 31 ? v.toInt() : 0;
    final src = str(raw['source'], 300);
    return BankPreset(
      id: id,
      bank: bank,
      product: str(raw['product'], 40),
      fee: fee.toInt(),
      tiers: AccountAuto.parseTiers(raw['tiers']),
      progressive: raw['progressive'] == true,
      deposit: raw['kind'] == 'deposit',
      tenors: tenors,
      feeDay: day(raw['feeDay']),
      payDay: day(raw['payDay']),
      waive:
          raw['waive'] is num &&
              (raw['waive'] as num) > 0 &&
              (raw['waive'] as num) <= 1000000000000
          ? (raw['waive'] as num).toInt()
          : 0,
      match: [
        if (raw['match'] is List)
          for (final w in (raw['match'] as List).take(12))
            if (w is String && w.trim().isNotEmpty) w.toLowerCase().trim(),
      ],
      hint: raw['hint'] is String ? str(raw['hint'], 140) : null,
      // hanya tautan https yang ditampilkan
      source: src.startsWith('https://') ? src : '',
      checked: str(raw['checked'], 10),
      verified: raw['verified'] == true,
      confidence: const {'high', 'medium', 'low'}.contains(raw['confidence'])
          ? raw['confidence'] as String
          : '',
    );
  }
}

class BankRates {
  final String updated;
  final List<BankPreset> products;
  const BankRates(this.updated, this.products);
  static const empty = BankRates('', []);

  static BankRates? parse(String body) {
    try {
      final d = jsonDecode(body);
      if (d is! Map || d['version'] != 1 || d['products'] is! List) return null;
      final list = [
        for (final p in (d['products'] as List).take(300))
          ?BankPreset.fromJson(p),
      ];
      if (list.isEmpty) return null;
      final u = d['updated'];
      return BankRates(u is String && u.length <= 10 ? u : '', list);
    } catch (_) {
      return null;
    }
  }

  /// Usulan untuk nama rekening, paling cocok dulu.
  List<BankPreset> suggest(String name) {
    final n = name.toLowerCase();
    if (n.trim().isEmpty) return const [];
    bool hit(String w) =>
        RegExp('(?<![a-z0-9])${RegExp.escape(w)}(?![a-z0-9])').hasMatch(n);
    final scored = <(BankPreset, int)>[];
    for (final p in products) {
      final score = p.match.where(hit).length;
      if (score > 0) scored.add((p, score));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final s in scored) s.$1];
  }
}

/// Memuat tarif: unduhan terakhir dari GitHub, atau bawaan aplikasi.
class BankRatesService {
  static const _cacheKey = 'bank_rates_v1';
  static const _atKey = 'bank_rates_at';
  static const _asset = 'assets/bank_rates.json';

  static String? get url => Env.hasUpdateRepo
      ? 'https://raw.githubusercontent.com/${Env.updateRepo}/main/$_asset'
      : null;

  static Future<BankRates> load() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey);
    if (cached != null) {
      final r = BankRates.parse(cached);
      if (r != null) return r;
    }
    try {
      return BankRates.parse(await rootBundle.loadString(_asset)) ??
          BankRates.empty;
    } catch (_) {
      return BankRates.empty;
    }
  }

  /// Unduh ulang paling sering seminggu sekali. true bila ada data baru.
  static Future<bool> refreshIfStale({bool force = false}) async {
    final u = url;
    if (u == null) return false;
    final prefs = await SharedPreferences.getInstance();
    final at = prefs.getInt(_atKey) ?? 0;
    if (!force &&
        DateTime.now().millisecondsSinceEpoch - at <
            const Duration(days: 7).inMilliseconds) {
      return false;
    }
    try {
      final res = await http
          .get(Uri.parse(u))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200 || res.bodyBytes.length > 256 * 1024) {
        return false;
      }
      final body = utf8.decode(res.bodyBytes);
      if (BankRates.parse(body) == null) return false; // rusak: pakai yang lama
      await prefs.setInt(_atKey, DateTime.now().millisecondsSinceEpoch);
      final changed = prefs.getString(_cacheKey) != body;
      await prefs.setString(_cacheKey, body);
      return changed;
    } catch (_) {
      return false;
    }
  }
}
