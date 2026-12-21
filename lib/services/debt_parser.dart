import '../data/debts.dart';
import 'quick_parser.dart';

/// Hasil membaca kalimat utang/piutang.
class DebtIntent {
  final DebtKind kind;
  final String person;
  final int? amount;
  final bool payment; // pembayaran / pengembalian, bukan utang baru
  const DebtIntent(this.kind, this.person, this.amount, {this.payment = false});

  String get label {
    if (payment) {
      return kind == DebtKind.utang
          ? 'Bayar utang ke $person'
          : '$person membayar piutang';
    }
    return kind == DebtKind.utang ? 'Utang ke $person' : 'Piutang: $person berutang ke kamu';
  }
}

/// Mengenali kalimat seperti:
/// - "utang A 50rb", "saya pinjam ke A 50rb", "A minjemin saya 50rb" -> utang
/// - "A utang sama saya 50rb", "A pinjam ke aku 50rb", "pinjemin A 50rb",
///   "kasih pinjam A 50rb", "piutang A 50rb" -> piutang
/// - "bayar utang ke A 20rb" -> bayar utang; "A bayar utang 20rb",
///   "A balikin 20rb" -> piutang dibayar
class DebtParser {
  static const _owe = {
    'utang', 'hutang', 'ngutang', 'ngehutang', 'berutang', 'berhutang',
    'pinjam', 'minjam', 'pinjem', 'minjem', 'meminjam', 'utangan',
  };
  static const _lend = {
    'pinjamkan', 'pinjemin', 'minjemin', 'minjamin', 'pinjamin',
    'meminjamkan', 'meminjami', 'ngutangin', 'hutangin', 'utangin',
    'ngutangi', 'mengutangi',
  };
  static const _me = {'saya', 'aku', 'gue', 'gw', 'sy', 'aq', 'ku', 'gua', 'daku'};
  static const _prep = {'ke', 'sama', 'dari', 'pada', 'kepada', 'ama', 'sm', 'dgn', 'dengan'};
  static const _pay = {
    'bayar', 'bayarin', 'membayar', 'mbayar', 'lunasi', 'melunasi', 'lunas',
    'nyicil', 'cicil', 'mencicil', 'balikin', 'kembalikan', 'ngembaliin',
    'mengembalikan', 'ngembalikan', 'transfer',
  };
  static const _returnWords = {
    'balikin', 'kembalikan', 'ngembaliin', 'mengembalikan', 'ngembalikan',
    'lunasi', 'melunasi',
  };
  static const _stop = {
    'uang', 'duit', 'sebesar', 'senilai', 'sebanyak', 'rp', 'ribu', 'rb',
    'juta', 'jt', 'k', 'untuk', 'buat', 'tadi', 'kemarin', 'hari', 'ini',
    'sudah', 'udah', 'dah', 'mau', 'akan', 'belum', 'masih', 'yang', 'dan',
    'si', 'ya', 'dong', 'nih', 'total', 'lagi', 'baru', 'kasih', 'beri',
    'pinjaman', 'piutang', 'sih', 'tuh', 'itu', 'nya', 'lho', 'loh', 'kok',
    'cash', 'tunai', 'semua', 'sebagian', 'sisa', 'minggu', 'bulan', 'depan',
    'lalu', 'pagi', 'siang', 'sore', 'malam', 'td', 'barusan', 'mohon', 'tolong',
    'catat', 'dicatat', 'nominal', 'dengan', 'via', 'pakai', 'pake', 'lewat',
  };

  static final _amountTok = RegExp(r'^(rp\.?)?\d[\d.,]*(ribu|rb|k|juta|jt|m)?$');

  static DebtIntent? parse(String input) {
    final norm = SpokenText.normalize(input.trim()).toLowerCase();
    final toks = norm
        .replaceAll(RegExp(r'[^a-z0-9.,\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty && !_amountTok.hasMatch(t))
        .toList();
    if (toks.isEmpty) return null;
    final amount = QuickParser.parse(input).amount;

    // ---- Pembayaran ----
    final hasOwe = toks.any(_owe.contains);
    final p = toks.indexWhere(_pay.contains);
    if (p >= 0 && (hasOwe || _returnWords.contains(toks[p]))) {
      final leftName = _name(toks.sublist(0, p));
      if (leftName != null) {
        // "A bayar utang 20rb" / "A balikin 20rb"
        return DebtIntent(DebtKind.piutang, leftName, amount, payment: true);
      }
      final rightName = _name(toks.sublist(p + 1));
      if (rightName == null) return null;
      return DebtIntent(DebtKind.utang, rightName, amount, payment: true);
    }

    // ---- "piutang A 50rb" ----
    final pi = toks.indexOf('piutang');
    if (pi >= 0) {
      final n = _name(toks.sublist(pi + 1)) ?? _name(toks.sublist(0, pi));
      return n == null ? null : DebtIntent(DebtKind.piutang, n, amount);
    }

    final k = toks.indexWhere((t) => _owe.contains(t) || _lend.contains(t));
    if (k < 0) return null;
    final left = toks.sublist(0, k);
    final right = toks.sublist(k + 1);
    // "kasih pinjam A" / "beri pinjaman" = meminjamkan
    final lend = _lend.contains(toks[k]) ||
        (k > 0 && (toks[k - 1] == 'kasih' || toks[k - 1] == 'beri'));
    final meNext = _startsWithMe(right);

    if (lend) {
      if (meNext) {
        // "A minjemin saya 50rb" -> saya berutang ke A
        final n = _name(left);
        return n == null ? null : DebtIntent(DebtKind.utang, n, amount);
      }
      final n = _name(right) ?? _name(left);
      return n == null ? null : DebtIntent(DebtKind.piutang, n, amount);
    }

    final leftName = _name(left);
    if (meNext || (leftName != null && _name(right) == null)) {
      // "A utang sama saya 50rb", "A pinjam 50rb"
      if (leftName == null) return null;
      return DebtIntent(DebtKind.piutang, leftName, amount);
    }
    // "utang A 50rb", "saya pinjam ke A"
    final n = _name(right);
    return n == null ? null : DebtIntent(DebtKind.utang, n, amount);
  }

  static bool _startsWithMe(List<String> t) {
    for (final w in t) {
      if (_me.contains(w)) return true;
      if (_prep.contains(w) || _stop.contains(w)) continue;
      return false;
    }
    return false;
  }

  /// Nama = kata-kata berurutan pertama yang bukan kata tugas (maks. 3).
  static String? _name(List<String> t) {
    final out = <String>[];
    for (final w in t) {
      final skip = _me.contains(w) ||
          _prep.contains(w) ||
          _stop.contains(w) ||
          _owe.contains(w) ||
          _lend.contains(w) ||
          _pay.contains(w) ||
          RegExp(r'^[\d.,]+$').hasMatch(w);
      if (skip) {
        if (out.isNotEmpty) break;
        continue;
      }
      out.add(w);
      if (out.length == 3) break;
    }
    if (out.isEmpty) return null;
    return out.map((w) => w[0].toUpperCase() + w.substring(1)).join(' ');
  }
}
