import '../data/models.dart';
import 'account_words.dart';
import 'date_words.dart';
import 'debt_parser.dart';
import 'quick_parser.dart';

/// Maksud satu potong kalimat.
enum VoiceKind { txn, transfer, goal, shared, obligation, debt }

/// Data milik user yang dipakai untuk mengenali maksud: (id, nama).
class VoiceContext {
  final List<(String, String)> accounts;
  final String? defaultAccountId;
  final List<(String, String)> goals;
  final List<(String, String)> shared;
  final List<(String, String)> obligations;
  const VoiceContext({
    this.accounts = const [],
    this.defaultAccountId,
    this.goals = const [],
    this.shared = const [],
    this.obligations = const [],
  });
}

class VoiceItem {
  final VoiceKind kind;

  /// Selalu terisi: bacaan sebagai transaksi biasa (nominal, tanggal, catatan).
  final QuickParse txn;

  /// Pindah saldo: rekening asal & tujuan (null = perlu dipilih).
  /// Setoran & cicilan: [fromId] = rekening yang disebut.
  final String? fromId;
  final String? toId;

  /// Tarik tunai, tetapi user belum punya rekening tunai.
  final bool needsCash;

  /// Target / tabungan bersama / cicilan yang dimaksud (null = perlu dipilih).
  final String? targetId;
  final DebtIntent? debt;

  const VoiceItem(
    this.kind,
    this.txn, {
    this.fromId,
    this.toId,
    this.needsCash = false,
    this.targetId,
    this.debt,
  });

  int? get amount => kind == VoiceKind.debt ? debt!.amount : txn.amount;
}

/// Mengenali maksud kalimat dengan aturan dan kamus. Seluruhnya berjalan di
/// HP: tanpa AI, tanpa internet, tanpa layanan pihak ketiga.
class VoiceReader {
  static List<VoiceItem> read(
    String input,
    VoiceContext ctx, {
    TxType defaultType = TxType.expense,
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    DateTime? day;
    return [
      for (final p in QuickParser.pieces(input, accounts: ctx.accounts))
        () {
          final own = QuickParser.parse(p,
              defaultType: defaultType, accounts: ctx.accounts, now: t);
          day = own.date ?? day;
          return _one(p, own.withDate(day), ctx, t);
        }(),
    ];
  }

  static final _debtWords = RegExp(
      r'\b(?:\w*utang\w*|piutang\w*|\w*pinj[ae]m\w*|minjem\w*|minjam\w*|kasbon|ngebon|\w*talang\w*)\b');
  static final _save = RegExp(
      r'\b(?:nabung(?:in)?|menabung|tabung(?:in|kan)?|nyelengin|celengan|sisih(?:in|kan)|nyisih(?:in|kan)|menyisihkan)\b');
  static final _maybeSave = RegExp(
      r'\b(?:setor(?:an)?|nyetor|simpan|nyimpan|nyimpen|isi|tambah(?:in)?|nambah(?:in)?|masukin|masukkan|tabungan|target)\b');
  static final _takeOut = RegExp(r'\b(?:ambil|tarik|narik|ngambil|pakai uang|dari tabungan)\b');
  static final _payVerb = RegExp(
      r'\b(?:bayar(?:in|kan)?|byr|membayar|lunas(?:in|i)?|nyicil|mencicil|cicil|angsur|setor|nyetor|perpanjang)\b');
  static final _billWord = RegExp(
      r'\b(?:cicilan|nyicil|cicil|mencicil|angsuran|kredit|sewa|langganan|kpr|asuransi|premi|tagihan|iuran|kontrakan|kos|kosan|kost)\b');
  static final _installment =
      RegExp(r'\b(?:cicil(?:an)?|nyicil|mencicil|angsuran|angsur)\b');

  /// Memindah uang sendiri, bukan mengirim ke orang.
  static final _shift = RegExp(
      r'\b(?:pindah(?:in|kan)?|mindah(?:in|kan)|memindahkan|mutasi|oper|alih(?:in|kan)|geser)\b');
  static final _ownMoney = RegExp(r'\b(?:dana|saldo|uang|duit|tabungan)\b');
  static final _fromTo = RegExp(r'\b(?:dari|dr)\b.*\bke\b|\bke\b.*\b(?:dari|dr)\b');

  static String? _real(String? id) => id == AccountWords.newCashId ? null : id;

  static final _cashOut = RegExp(
      r'\b(?:tarik|narik|ambil|ngambil)\s+(?:uang\s+|duit\s+)?(?:tunai|cash|kontan)\b|\b(?:tarik|narik|ambil|ngambil)\b.*\b(?:di|dari|lewat)\s+atm\b');
  static final _takeCash =
      RegExp(r'\b(?:tarik|narik|ambil|ngambil)\s+(?:uang|duit|saldo)\b|\b(?:tarik|narik)\b');
  static final _topUp = RegExp(r'\b(?:top\s?up|isi(?:\s+ulang)?)\b');
  static final _depositCash = RegExp(r'\b(?:setor|nyetor)\b');
  static final _move =
      RegExp(r'\b(?:transfer|tf|trf|nransfer|pindah(?:in|kan)?|mindah(?:in|kan)|geser|kirim)\b');
  static final _together = RegExp(r'\b(?:bersama|bareng|berdua|patungan)\b');

  static VoiceItem _one(
      String piece, QuickParse txn, VoiceContext ctx, DateTime now) {
    final plain = VoiceItem(VoiceKind.txn, txn);
    final day = DateWords.find(piece, now);
    final text = (day == null
            ? piece
            : piece.replaceRange(day.start, day.end, ' '))
        .toLowerCase();
    final accs = AccountWords.find(text, AccountWords.withCash(ctx.accounts));
    // Kalimat tanpa nama rekening, untuk mencocokkan nama lain.
    var bare = text;
    for (final a in accs.reversed) {
      bare = bare.replaceRange(a.start, a.end, ' ');
    }

    if (!_debtWords.hasMatch(text)) {
      final o = _obligation(bare, txn, accs, ctx);
      if (o != null) return o;
      final g = _saving(bare, txn, accs, ctx);
      if (g != null) return g;
      final m = _transfer(text, bare, txn, accs, ctx);
      if (m != null) return m;
    }
    final d = DebtParser.parseWithAccounts(piece, ctx.accounts);
    if (d != null) return VoiceItem(VoiceKind.debt, txn, debt: d);
    // "bayar cicilan 500 ribu" tanpa nama: tanyakan cicilan yang mana.
    if (ctx.obligations.isNotEmpty && _installment.hasMatch(bare)) {
      return VoiceItem(VoiceKind.obligation, txn, fromId: _real(accs.firstOrNull?.id));
    }
    return plain;
  }

  // ---------- Pindah saldo ----------

  static VoiceItem? _transfer(
    String text,
    String bare,
    QuickParse txn,
    List<AccountHit> accs,
    VoiceContext ctx,
  ) {
    if (ctx.accounts.isEmpty) return null;
    final shift = _shift.hasMatch(bare);
    // "pindah dana dari BCA ke Krom" jelas maksudnya walau tanpa nominal.
    if (txn.amount == null && !shift) return null;
    VoiceItem move(String? from, String? to, {bool needsCash = false}) => VoiceItem(
          VoiceKind.transfer,
          txn,
          fromId: from == to ? null : _real(from),
          toId: _real(to),
          needsCash: needsCash || to == AccountWords.newCashId,
        );
    final cash =
        ctx.accounts.where((a) => AccountWords.isCash(a.$2)).firstOrNull?.$1;
    final others = accs
        .where((a) => a.id != cash && a.id != AccountWords.newCashId)
        .toList();
    final main = ctx.defaultAccountId;
    final alone = _leftover(bare).isEmpty;

    // Tarik tunai: dari bank ke dompet.
    if (_cashOut.hasMatch(text) ||
        (_takeCash.hasMatch(text) && alone && others.length < 2)) {
      final from = others.firstOrNull?.id ?? (main == cash ? null : main);
      return move(from, cash, needsCash: cash == null);
    }

    final incoming = RegExp(r'\b(?:terima|dapat|dapet|masuk|ditransfer|dikirim\w*)\b')
        .hasMatch(text);

    // Dua rekening sendiri disebut sekaligus.
    if (accs.length >= 2 &&
        (QuickParser.moveVerb.hasMatch(bare) ||
            // "BCA ke Krom 200 ribu"
            (alone && !incoming && accs.any((a) => a.into)))) {
      final into = accs.where((a) => a.into).firstOrNull;
      final out = accs.where((a) => a.out).firstOrNull;
      final a = accs[0], b = accs[1];
      if (into != null) {
        return move((out ?? accs.firstWhere((x) => x.id != into.id)).id, into.id);
      }
      if (out != null) {
        return move(out.id, accs.firstWhere((x) => x.id != out.id).id);
      }
      return _topUp.hasMatch(bare) ? move(b.id, a.id) : move(a.id, b.id);
    }
    // Memindah uang, tetapi rekeningnya tidak dikenali: biarkan user memilih.
    if (shift && ctx.accounts.length > 1 && !incoming) {
      final a = accs.firstOrNull;
      if (a != null && (a.out || a.into || alone)) {
        return a.out ? move(a.id, null) : move(main == a.id ? null : main, a.id);
      }
      if (a == null && _ownMoney.hasMatch(bare) && (alone || _fromTo.hasMatch(bare))) {
        return move(null, null);
      }
    }
    if (txn.amount == null) return null;
    if (accs.length != 1 || !alone || incoming || ctx.accounts.length < 2) return null;

    // Satu rekening disebut, tanpa nama orang atau barang.
    final a = accs.single;
    if (_depositCash.hasMatch(bare) && !a.out) return move(cash, a.id);
    if (_topUp.hasMatch(bare) && !a.out) return move(main, a.id);
    if (_move.hasMatch(bare)) {
      return a.out ? move(a.id, null) : move(main, a.id);
    }
    if (_save.hasMatch(bare) && a.into) return move(main, a.id);
    return null;
  }

  static const _filler = {
    'saldo', 'uang', 'duit', 'dana', 'rp', 'sebesar', 'senilai', 'sejumlah',
    'dari', 'ke', 'di', 'pakai', 'pake', 'via', 'lewat', 'tadi', 'aku', 'saya',
    'gue', 'gw', 'sudah', 'udah', 'barusan', 'baru', 'buat', 'untuk', 'atm',
    'tunai', 'cash', 'kontan', 'rekening', 'rek', 'bank', 'ya', 'dong', 'deh',
    'nih', 'tolong', 'catat', 'catet', 'dan', 'terus', 'habis', 'abis', 'eh',
    'transfer', 'tf', 'trf', 'nransfer', 'pindah', 'pindahin', 'pindahkan',
    'mindahin', 'mindahkan', 'memindahkan', 'mutasi', 'oper', 'alihin', 'alihkan',
    'masukin', 'masukkan', 'geser', 'kirim', 'top', 'up', 'topup', 'isi',
    'ulang', 'setor', 'nyetor', 'tarik', 'narik', 'ambil', 'ngambil', 'simpan',
    'nabung', 'menabung', 'tabung', 'tabungan', 'bayar', 'bayarin', 'cicilan',
    'nyicil', 'cicil', 'angsuran', 'tagihan', 'bulan', 'ini', 'yang', 'yg',
    'lunas', 'lunasin', 'sebanyak', 'target', 'aja', 'saja', 'lagi', 'sendiri',
  };

  static final _amount = RegExp(
      r'(?:rp\.?\s*)?\d[\d.,]*\s*(?:ribu|rb|k|juta|jt|miliar|m)?(?![a-z])');

  /// Kata bermakna yang tersisa setelah nominal dan kata tugas dibuang.
  static List<String> _leftover(String text) => [
        for (final m in RegExp(r'[a-z]+').allMatches(text.replaceAll(_amount, ' ')))
          if (!_filler.contains(m[0]) && m[0]!.length > 1) m[0]!,
      ];

  // ---------- Target & tabungan bersama ----------

  static VoiceItem? _saving(
    String bare,
    QuickParse txn,
    List<AccountHit> accs,
    VoiceContext ctx,
  ) {
    final strong = _save.hasMatch(bare);
    if (!strong && (!_maybeSave.hasMatch(bare) || _takeOut.hasMatch(bare))) {
      return null;
    }
    final from = accs.where((a) => !a.into).firstOrNull?.id ??
        (accs.length == 1 && !strong ? accs.first.id : null);
    VoiceItem item(VoiceKind k, String? id) =>
        VoiceItem(k, txn, targetId: id, fromId: _real(from));

    final together = _together.hasMatch(bare);
    final g = _named(bare, ctx.goals), s = _named(bare, ctx.shared);
    if (s.score > 0 && (s.score > g.score || (together && s.score == g.score))) {
      return item(VoiceKind.shared, s.id);
    }
    if (g.score > 0) return item(VoiceKind.goal, g.id);
    if (together && ctx.shared.isNotEmpty) {
      return item(VoiceKind.shared, ctx.shared.length == 1 ? ctx.shared.first.$1 : null);
    }
    if (!strong) return null;
    // "nabung 100 ribu ke Bibit": tujuannya rekening, bukan target.
    if (accs.any((a) => a.into)) return null;
    if (ctx.goals.isNotEmpty) {
      return item(VoiceKind.goal, ctx.goals.length == 1 && _leftover(bare).isEmpty
          ? ctx.goals.first.$1
          : null);
    }
    return null;
  }

  // ---------- Cicilan & tagihan rutin ----------

  static VoiceItem? _obligation(
    String bare,
    QuickParse txn,
    List<AccountHit> accs,
    VoiceContext ctx,
  ) {
    if (ctx.obligations.isEmpty) return null;
    final bill = _billWord.hasMatch(bare);
    if (!bill && !_payVerb.hasMatch(bare)) return null;
    final n = _named(bare, ctx.obligations);
    if (n.score == 0 || n.id == null) return null;
    // "bayar parkir motor" bukan "Cicilan Motor": tanpa kata cicilan/sewa/dll,
    // tidak boleh ada kata lain di luar nama tagihannya.
    if (!bill && _leftover(bare).any((w) => !n.words.contains(w))) return null;
    return VoiceItem(VoiceKind.obligation, txn,
        targetId: n.id, fromId: _real(accs.firstOrNull?.id));
  }

  static const _generic = {
    'cicilan', 'kredit', 'angsuran', 'bayar', 'sewa', 'tagihan', 'beli',
    'dana', 'tabungan', 'target', 'untuk', 'buat', 'nabung', 'uang', 'dan',
    'yang', 'bulanan', 'baru', 'bersama', 'langganan', 'iuran', 'the', 'ke',
  };

  /// Nama yang paling cocok dengan kalimat. [id] null bila seri.
  static ({String? id, double score, Set<String> words}) _named(
      String text, List<(String, String)> items) {
    final said = RegExp(r'[a-z0-9]+').allMatches(text).map((m) => m[0]!).toSet();
    String? id;
    var best = 0.0;
    var words = <String>{};
    for (final (i, name) in items) {
      final all = RegExp(r'[a-z0-9]+')
          .allMatches(name.toLowerCase())
          .map((m) => m[0]!)
          .where((w) => w.length > 1)
          .toSet();
      final key = all.difference(_generic);
      final want = key.isEmpty ? all : key;
      final hit = {
        for (final w in want)
          for (final x in said)
            if (_same(w, x)) x,
      };
      if (want.isEmpty || hit.isEmpty) continue;
      // Kata umum hanya memecah seri: "bayar sewa kos" vs "cicilan kos".
      final extra = all.where(said.contains).length / 100;
      final score = hit.length / want.length + hit.length / 10 + extra;
      if (score > best + 1e-9) {
        best = score;
        id = i;
        words = {...all, ...hit};
      } else if ((score - best).abs() < 1e-9) {
        id = null;
      }
    }
    return (id: id, score: best, words: words);
  }

  static bool _same(String a, String b) =>
      a == b ||
      '${a}nya' == b ||
      (a.length >= 4 && b.length >= 4 && AccountWords.sound(a) == AccountWords.sound(b)) ||
      (a.length >= 5 && b.length >= 5 && a[0] == b[0] && QuickParser.oneTypo(a, b));
}
