import 'quick_parser.dart';

/// Rekening yang disebut di kalimat. [start]..[end] termasuk kata depannya
/// ("pakai bank"), [coreStart]..[end] hanya namanya.
typedef AccountHit = ({
  String id,
  int start,
  int end,
  int coreStart,
  bool out, // "dari/pakai X"
  bool into, // "ke X"
  bool exact, // ditulis persis; false = salah dengar yang dikenali
});

/// Mengenali nama rekening walau salah dengar: "chrome" = Krom,
/// "gope" = GoPay, "si bank" = SeaBank. Aturan dan daftar saja, tanpa AI.
///
/// PENTING: logika yang sama ada di android/.../AccountWords.kt (pop-up).
class AccountWords {
  /// Penanda "Tunai" bila user menyebut cash tetapi belum punya rekeningnya.
  static const newCashId = '__tunai';

  static const cashWords = {'tunai', 'cash', 'kontan', 'dompet'};
  static const _cashHeard = ['kes', 'kesh', 'kas', 'cas', 'chas', 'cast', 'kash'];

  /// Sebutan dan salah dengar yang umum untuk bank & e-wallet.
  static const nicknames = <String, List<String>>{
    'bca': ['bisiei', 'becea', 'beca', 'bece', 'bisia', 'besea', 'bcah'],
    'bri': ['beeri', 'berei', 'brimo'],
    'bni': ['beeni', 'benei', 'beenei'],
    'btn': ['beten', 'beteen', 'beteten'],
    'bsi': ['beesi', 'besei', 'bisyi', 'byond'],
    'mandiri': ['livin', 'livinmandiri', 'mandri'],
    'gopay': ['gope', 'gopai', 'gopei', 'gopey', 'gopi', 'kopay', 'gopeh'],
    'ovo': ['ofo', 'offo', 'oppo', 'ovu', 'obo', 'ofoh'],
    'dana': ['dhana', 'danah'],
    'shopeepay': ['spay', 'sopipay', 'shopipay', 'sopipei', 'sopay', 'shopepay'],
    'linkaja': ['lingaja', 'lingkaja', 'linkaj'],
    'seabank': ['sibank', 'cbank', 'seabang', 'sibang', 'siebank', 'sebank'],
    'jago': ['jagoan', 'jagoh', 'jaguh', 'jagoo'],
    'jenius': ['genius', 'jinius', 'jeniyus'],
    'blu': ['blue', 'blubca', 'bluebca', 'bluebisiei'],
    'krom': [
      'chrome', 'crom', 'crome', 'kromo', 'krum', 'grom', 'krong', 'korom', //
      'karom', 'kram', 'from', 'chromebank', 'krone', 'chrom', 'kroom',
    ],
    'neo': ['nio', 'neobank', 'neocommerce', 'niobank'],
    'allo': ['alo', 'alobank', 'halobank', 'hallobank'],
    'saqu': ['saku', 'sakku', 'banksaku'],
    'superbank': ['superbang', 'supabank'],
    'cimb': ['simbi', 'cimbniaga', 'simb', 'niaga', 'octo'],
    'danamon': ['danamond', 'dinamon'],
    'maybank': ['mebank', 'maibank', 'meibank'],
    'ocbc': ['osibisi', 'nisp', 'ocbcnisp', 'nyala'],
    'permata': ['permatabank'],
    'astrapay': ['astrapei', 'astrape'],
    'isaku': ['aisaku'],
    'bibit': ['bibid', 'bibits'],
    'flip': ['plip', 'filip'],
  };

  static const _generic = {
    'bank', 'rekening', 'rek', 'tabungan', 'utama', 'pribadi', 'gaji', 'akun',
    'kartu', 'debit', 'kredit', 'saving', 'savings', 'payroll', 'my', 'ku',
    'saya', 'dan', 'digital', 'syariah', 'mobile', 'm', 'wallet', 'e',
    'pay', 'card', 'account', 'tahapan', 'harian', 'biasa', 'baru', 'lama',
  };

  /// Kata biasa yang kebetulan juga nama rekening: "pindah dana dari BCA".
  static const _ordinary = {'dana', 'dompet', 'saku', 'uang', 'tabungan', 'line'};
  static const _prep = {
    'pakai', 'pake', 'pk', 'pakek', 'via', 'dari', 'dr', 'lewat', 'ke', 'di',
    'dengan', 'rekening', 'rek', 'bank', 'akun', 'saldo', 'up', 'topup', 'isi',
    'atm', 'kartu', 'masuk',
  };
  static const _notDana = {
    'darurat', 'pensiun', 'masuk', 'bos', 'desa', 'sehat', 'umum', 'talangan', //
    'cadangan', 'pendidikan', 'nikah', 'liburan',
  };

  static final _tok = RegExp(r'[a-z0-9]+');
  static final _digitsOnly = RegExp(r'^\d+$');
  static final _unitNext = RegExp(r'^(?:\s*(?:ribu|rb|k|juta|jt|miliar|m)\b|[.,]\d)');
  static final _afterAmount =
      RegExp(r'(?:\d|\d\s*(?:ribu|rb|k|juta|jt|miliar|m))\s*$');
  static final _gap = RegExp(r'^[\s._-]*$');
  static final _lead = RegExp(
      r'(?:(?<=\S\s)(?:bayar(?:nya)?|dibayar)\s+)?(?:\b(?:pakai|pake|pakek|pk|via|dari|dr|lewat|ke|di|dengan)\s+(?:(?:rekening|rek|bank|akun|saldo|uang|duit|kartu|atm)\s+)*|\b(?:(?:rekening|rek|bank|akun|saldo|kartu|atm)\s+)+)$');
  static final _bareCashLead = RegExp(r'(?<=\S\s)(?:bayar(?:nya)?|dibayar)\s+$');
  static final _out = RegExp(r'\b(?:dari|dr|pakai|pake|pakek|pk|via|lewat|dengan)\b');
  static final _into = RegExp(r'\bke\b');

  /// Bunyi kata menurut lidah Indonesia: "chrome", "crom", "krom" -> "krom".
  static String sound(String s) {
    var t = s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    for (final (a, b) in const [
      ('sh', 's'), ('sy', 's'), ('ch', 'k'), ('ph', 'f'), ('ck', 'k'), //
      ('dj', 'j'), ('oo', 'u'), ('oe', 'u'), ('ee', 'i'), ('ea', 'i'), //
      ('ay', 'e'), ('ai', 'e'), ('ey', 'e'), ('ei', 'e'), //
      ('c', 'k'), ('q', 'k'), ('x', 'ks'), ('v', 'f'), ('z', 's'), ('y', 'i'),
    ]) {
      t = t.replaceAll(a, b);
    }
    t = t.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
    if (t.length > 4) t = t.replaceFirst(RegExp(r'(?<=[^aiueo])e$|h$'), '');
    return t;
  }

  static bool isCash(String name) =>
      _tok.allMatches(name.toLowerCase()).any((m) => cashWords.contains(m[0]));

  /// Tambahkan "Tunai" bayangan bila user belum punya rekening tunai.
  static List<(String, String)> withCash(List<(String, String)> accounts) =>
      accounts.isEmpty || accounts.any((a) => isCash(a.$2))
          ? accounts
          : [...accounts, (newCashId, 'Tunai')];

  /// (sebutan, id, kuat, perlu kata depan). Kuat = nama aslinya.
  static List<({String word, String id, bool strong, bool guard})> _aliases(
      List<(String, String)> accounts) {
    final out = <({String word, String id, bool strong, bool guard})>[];
    final owners = <String, Set<String>>{};
    final weak = <String, Set<String>>{};
    for (final (id, name) in accounts) {
      final words = [for (final m in _tok.allMatches(name.toLowerCase())) m[0]!];
      if (words.isEmpty) continue;
      final joined = words.join();
      out.add((
        word: joined,
        id: id,
        strong: true,
        guard: words.length == 1 && _isPlainWord(joined),
      ));
      for (final w in words) {
        if (w.length >= 3 && !_generic.contains(w)) (owners[w] ??= {}).add(id);
      }
      if (words.any(cashWords.contains)) {
        for (final w in cashWords) {
          (owners[w] ??= {}).add(id);
        }
        for (final w in _cashHeard) {
          (weak[w] ??= {}).add(id);
        }
      }
      for (final e in nicknames.entries) {
        if (words.contains(e.key) ||
            joined == e.key ||
            (e.key.length >= 5 && joined.contains(e.key))) {
          (owners[e.key] ??= {}).add(id);
          for (final w in e.value) {
            (weak[w] ??= {}).add(id);
          }
        }
      }
    }
    // Sebutan milik >1 rekening tidak bisa dipastikan: dilewati.
    for (final e in owners.entries) {
      if (e.value.length == 1) {
        out.add((word: e.key, id: e.value.first, strong: true, guard: _isPlainWord(e.key)));
      }
    }
    for (final e in weak.entries) {
      if (e.value.length == 1 && !owners.containsKey(e.key)) {
        out.add((word: e.key, id: e.value.first, strong: false, guard: true));
      }
    }
    return out;
  }

  static bool _isPlainWord(String w) =>
      _ordinary.contains(w) ||
      _generic.contains(w) ||
      QuickParser.people.contains(w) ||
      QuickParser.isKeyword(w);

  /// Semua rekening yang disebut, urut kemunculan (satu per rekening).
  static List<AccountHit> find(String text, List<(String, String)> accounts) {
    if (accounts.isEmpty) return const [];
    final lower = text.toLowerCase();
    final toks = _tok.allMatches(lower).toList();
    final aliases = _aliases(accounts);
    final moving = QuickParser.moveVerb.hasMatch(lower);
    final cands = <({String id, int start, int end, int score})>[];
    for (var i = 0; i < toks.length; i++) {
      final prev = i > 0 ? toks[i - 1][0]! : '';
      final prep = _prep.contains(prev);
      final afterAmount = _afterAmount.hasMatch(lower.substring(0, toks[i].start));
      var joined = '';
      for (var j = i; j < toks.length && j < i + 4; j++) {
        if (j > i && !_gap.hasMatch(lower.substring(toks[j - 1].end, toks[j].start))) break;
        joined += toks[j][0]!;
        final end = toks[j].end;
        if (_digitsOnly.hasMatch(toks[j][0]!) && _unitNext.hasMatch(lower.substring(end))) {
          break; // itu nominal, bukan bagian nama
        }
        final next = j + 1 < toks.length ? toks[j + 1][0]! : '';
        final near = prep || afterAmount;
        final snd = sound(joined);
        final plain = _isPlainWord(joined) || QuickParser.notNames.contains(joined);
        for (final a in aliases) {
          var score = 0;
          if (joined == a.word) {
            if (joined == 'cash' && next == 'back') continue;
            if (a.guard && a.strong) {
              if (_ordinary.contains(joined)) {
                final starts = i == 0 && next == 'ke';
                if (_notDana.contains(next) ||
                    !(near || starts) ||
                    (afterAmount && !prep && moving && (next == 'dari' || next == 'ke'))) {
                  continue;
                }
              } else if (!prep) {
                continue;
              }
            }
            if (!a.strong && !(near || moving)) continue;
            score = a.strong ? 1000 : 600;
          } else if (a.strong && !plain && joined.length >= 3 && a.word.length >= 3) {
            final want = sound(a.word);
            if (snd == want && (want.length >= 4 || near || moving)) {
              score = 400;
            } else if (joined.length >= 5 &&
                a.word.length >= 5 &&
                joined[0] == a.word[0] &&
                !a.guard &&
                near &&
                QuickParser.oneTypo(joined, a.word)) {
              score = 200;
            }
          }
          if (score > 0) {
            cands.add((id: a.id, start: toks[i].start, end: end, score: score + joined.length));
          }
        }
      }
    }
    cands.sort((a, b) =>
        a.score != b.score ? b.score.compareTo(a.score) : a.start.compareTo(b.start));
    final picked = <({String id, int start, int end, int score})>[];
    for (final c in cands) {
      if (picked.any((p) => p.id == c.id || (c.start < p.end && p.start < c.end))) continue;
      picked.add(c);
    }
    picked.sort((a, b) => a.start.compareTo(b.start));
    final out = <AccountHit>[];
    var limit = 0;
    for (final p in picked) {
      final before = lower.substring(limit, p.start);
      final m = _lead.firstMatch(before) ?? _bareCashLead.firstMatch(before);
      final lead = m == null ? '' : m[0]!;
      out.add((
        id: p.id,
        start: p.start - lead.length,
        end: p.end,
        coreStart: p.start,
        out: _out.hasMatch(lead),
        into: _into.hasMatch(lead),
        exact: p.score >= 1000,
      ));
      limit = p.end;
    }
    return out;
  }

  /// Rekening untuk satu transaksi: "pakai/dari X" menang atas yang lain.
  static AccountHit? pick(String text, List<(String, String)> accounts) {
    final all = find(text, accounts);
    return all.where((h) => h.out).firstOrNull ?? all.firstOrNull;
  }

  /// Ganti nama yang salah dengar dengan nama rekeningnya, supaya user
  /// melihat "Krom", bukan "chrome".
  static String repair(String text, List<(String, String)> accounts) {
    var out = text;
    for (final h in find(text, accounts).reversed) {
      if (h.exact) continue;
      final name = accounts.firstWhere((a) => a.$1 == h.id).$2;
      out = out.replaceRange(h.coreStart, h.end, name);
    }
    return out;
  }
}
