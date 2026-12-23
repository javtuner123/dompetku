import '../data/debts.dart';
import 'account_words.dart';
import 'quick_parser.dart';

/// Hasil membaca kalimat utang/piutang. Selalu dikonfirmasi user dulu.
class DebtIntent {
  final DebtKind kind;
  final String person; // bisa kosong bila nama tidak tertangkap
  final int? amount;
  final bool payment; // pembayaran / pengembalian, bukan utang baru

  /// Rekening yang disebut, mis. "pakai BCA". Bisa [AccountWords.newCashId]
  /// bila menyebut tunai tetapi belum ada rekeningnya.
  final String? accountId;

  /// Tidak ada uang yang masuk ke rekening ("ditalangin makan", "ngebon").
  final bool noCash;
  const DebtIntent(this.kind, this.person, this.amount,
      {this.payment = false, this.accountId, this.noCash = false});

  String get label {
    final who = person.isEmpty ? '(nama belum terbaca)' : person;
    if (payment) {
      return kind == DebtKind.utang ? 'Aku bayar utang ke $who' : '$who bayar utangnya ke aku';
    }
    return kind == DebtKind.utang ? 'Aku berutang ke $who' : '$who berutang ke aku';
  }
}

/// Pengenal kalimat utang/piutang yang luwes (bahasa santai).
///
/// Tidak menunggu pola baku: kalimat dipecah jadi kata, lalu dicari
/// "siapa memberi ke siapa" dari kata kerja (utang/pinjam/minjemin/
/// dipinjami/bayar/balikin/...) dan posisi "aku/saya/gue" terhadapnya.
/// Nama diambil dari penanda eksplisit ("atas nama Andi", "namanya Andi",
/// "si Andi") atau kata yang bukan kata tugas. Hasilnya selalu ditampilkan
/// untuk dicek sebelum disimpan.
class DebtParser {
  static const _me = {
    'saya', 'aku', 'gue', 'gua', 'gw', 'sy', 'aq', 'ane', 'daku', 'ku', 'diriku',
  };
  static const _prep = {
    'ke', 'sama', 'dari', 'pada', 'kepada', 'ama', 'sm', 'dgn', 'dengan', 'ma', 'bareng',
  };
  // berutang / meminjam (subjek = yang berutang)
  static const _owe = {
    'utang', 'hutang', 'ngutang', 'ngehutang', 'berutang', 'berhutang', 'utangan',
    'pinjam', 'minjam', 'pinjem', 'minjem', 'meminjam', 'pinjaman', 'pinjeman',
    'kasbon', 'ngebon', 'nunggak',
  };
  // meminjamkan (subjek = yang memberi pinjaman)
  static const _lend = {
    'pinjamkan', 'pinjemin', 'minjemin', 'minjamin', 'pinjamin', 'meminjamkan',
    'meminjami', 'pinjami', 'ngutangin', 'hutangin', 'utangin', 'ngutangi',
    'mengutangi', 'talangin', 'nalangin', 'nalangi', 'menalangi', 'talangi',
    'modalin', 'minjemkan',
  };
  // dipinjami / dihutangi: penerima (subjek) berutang ke pelaku
  static const _passiveLend = {
    'dipinjemin', 'dipinjamin', 'dipinjami', 'dipinjamkan', 'diutangin',
    'dihutangin', 'diutangi', 'dihutangi', 'ditalangin', 'ditalangi',
    'dimodalin',
  };
  // dipinjam: barang/uang milik subjek dipinjam pelaku
  static const _passiveOwe = {'dipinjam', 'dipinjem', 'diutang', 'dihutang'};
  static const _pay = {
    'bayar', 'bayarin', 'membayar', 'mbayar', 'lunasi', 'lunasin', 'melunasi',
    'lunas', 'nyicil', 'cicil', 'mencicil', 'nyicilin', 'balikin', 'kembalikan',
    'ngembaliin', 'mengembalikan', 'ngembalikan', 'ganti', 'gantiin', 'ngganti',
    'nyetor', 'transferin',
  };
  // "udah dibayar/dicicil/dibalikin": pembayaran (pasif)
  static const _passivePay = {
    'dibayar', 'dibayarin', 'dilunasi', 'dilunasin', 'dicicil', 'dibalikin',
    'dikembalikan', 'dikembaliin', 'diganti', 'digantiin',
  };
  static const _returnWords = {
    'balikin', 'kembalikan', 'ngembaliin', 'mengembalikan', 'ngembalikan',
    'lunasi', 'lunasin', 'melunasi', 'lunas', 'nyicil', 'cicil', 'mencicil',
    'nyicilin', 'gantiin',
  };
  // "kasih Andi 50rb nanti dibalikin" = meminjamkan
  static const _give = {'kasih', 'ngasih', 'beri', 'memberi', 'kirim', 'ngirim', 'transfer', 'tf', 'transferin'};
  static const _willReturn = {
    'dibalikin', 'dikembalikan', 'diganti', 'digantiin', 'dikembaliin', 'dicicil',
  };
  static const _nameMarkers = {'namanya', 'bernama', 'si'};
  static const _future = {'nanti', 'ntar', 'besok', 'lusa', 'depan', 'mau', 'akan', 'janji', 'janjinya', 'bakal'};
  static const _honorific = {'pak', 'bu', 'bapak', 'ibu', 'mas', 'mbak', 'bang', 'kak', 'om', 'tante', 'koh', 'ci', 'cik'};
  static const _stop = {
    'uang', 'duit', 'dana', 'sebesar', 'senilai', 'sebanyak', 'rp', 'ribu', 'rb',
    'juta', 'jt', 'k', 'perak', 'rebu', 'untuk', 'buat', 'tadi', 'kemarin', 'kemaren',
    'hari', 'ini', 'itu', 'sudah', 'udah', 'dah', 'mau', 'akan', 'belum', 'blm',
    'masih', 'yang', 'yg', 'dan', 'atau', 'ya', 'dong', 'deh', 'nih', 'tuh', 'sih',
    'kan', 'kok', 'lho', 'loh', 'aja', 'saja', 'juga', 'gitu', 'tapi', 'terus',
    'trus', 'lalu', 'nanti', 'ntar', 'besok', 'lusa', 'barusan', 'td', 'minggu',
    'bulan', 'depan', 'pagi', 'siang', 'sore', 'malam', 'total', 'lagi', 'baru',
    'tolong', 'catat', 'catet', 'dicatat', 'mohon', 'nominal', 'nominalnya',
    'jumlah', 'jumlahnya', 'ada', 'orang', 'seseorang', 'teman', 'temen', 'temanku',
    'kawan', 'dia', 'beliau', 'mereka', 'atas', 'nama', 'punya', 'karena',
    'soalnya', 'biar', 'cash', 'tunai', 'via', 'pakai', 'pake', 'lewat', 'semua',
    'sebagian', 'sisa', 'sisanya', 'full', 'kali', 'cuma', 'hanya', 'tolongin',
    'piutang', 'kayaknya', 'katanya', 'janji', 'janjinya', 'bilang', 'minta',
    'pas', 'waktu', 'jadi', 'jadinya', 'oke', 'ok', 'eh', 'nah', 'si', 'para',
    'balik', 'kembali', 'nya', 'tanggal', 'tgl', 'sekitar', 'kurang', 'lebih',
    'harus', 'wajib', 'tagih', 'nagih', 'ditagih', 'menagih', 'saldo', 'bank',
  };

  static final _amountTok = RegExp(r'^(rp\.?)?\d[\d.,]*(ribu|rb|rebu|k|juta|jt|m)?$');
  static final _digits = RegExp(r'^[\d.,]+$');

  static bool _isVerb(String w) =>
      _owe.contains(w) ||
      _lend.contains(w) ||
      _passiveLend.contains(w) ||
      _passiveOwe.contains(w) ||
      _pay.contains(w) ||
      _passivePay.contains(w) ||
      _give.contains(w) ||
      _willReturn.contains(w);

  /// "utangnya" -> "utang", "duitku" -> "aku duit".
  static List<String> _tokens(String input) {
    final norm = SpokenText.normalize(input.trim()).toLowerCase();
    final raw = norm
        .replaceAll(RegExp(r'[^a-z0-9.,\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty && !_amountTok.hasMatch(t));
    final out = <String>[];
    for (var t in raw) {
      if (t.length > 4 && t.endsWith('nya')) {
        final base = t.substring(0, t.length - 3);
        if (_isVerb(base) || _stop.contains(base)) t = base;
      }
      if (t.length > 3 && t.endsWith('ku') && !_me.contains(t)) {
        final base = t.substring(0, t.length - 2);
        if (_isVerb(base) || _stop.contains(base)) {
          out
            ..add('aku')
            ..add(base);
          continue;
        }
      }
      out.add(t);
    }
    return out;
  }

  /// Kata kategori ("makan", "bensin", ...) bukan bagian nama.
  static final Set<String> _things = {
    for (final m in [QuickParser.expenseKeywords, QuickParser.incomeKeywords])
      for (final l in m.values)
        for (final k in l)
          if (!k.contains(' ')) k,
    'beli', 'bayarin', 'jajan', 'ongkos', 'biaya', 'modal', 'keperluan', 'urusan',
  }
    ..removeAll(_honorific)
    // "utang mama 50rb": mama = nama, bukan kategori keluarga.
    ..removeAll(const {
      'mama', 'mamah', 'mami', 'emak', 'bunda', 'papa', 'papah', 'ayah', 'abah',
      'kakak', 'adik', 'nenek', 'kakek', 'mertua', 'sepupu', 'ponakan',
    });

  static bool _skip(String w) =>
      _things.contains(w) ||
      _me.contains(w) ||
      _prep.contains(w) ||
      _stop.contains(w) ||
      _isVerb(w) ||
      _digits.hasMatch(w);

  /// Nama = kata berurutan pertama yang bukan kata tugas (maks. 3 kata;
  /// gelar seperti "pak"/"bu" ikut di depan).
  static String? _name(List<String> t) {
    final out = <String>[];
    for (final w in t) {
      if (_honorific.contains(w) && out.isEmpty) {
        out.add(w);
        continue;
      }
      if (_skip(w)) {
        if (out.isNotEmpty && !_honorific.contains(out.last)) break;
        if (out.isNotEmpty) out.clear();
        continue;
      }
      out.add(w);
      if (out.length == 3) break;
    }
    if (out.isEmpty || out.every(_honorific.contains)) return null;
    return out.map((w) => w[0].toUpperCase() + w.substring(1)).join(' ');
  }

  /// Nama setelah "atas nama", "namanya", "bernama", "si".
  static String? _explicitName(List<String> t) {
    for (var i = 0; i < t.length; i++) {
      final marker = _nameMarkers.contains(t[i]) ||
          (t[i] == 'nama' && i > 0 && t[i - 1] == 'atas');
      if (!marker) continue;
      final n = _name(t.sublist(i + 1));
      if (n != null) return n;
    }
    return null;
  }

  // "temen gue", "uang saya": "gue/saya" di sini pemilik, bukan pelaku.
  static const _possessed = {
    'teman', 'temen', 'kawan', 'adik', 'adek', 'kakak', 'abang', 'sepupu',
    'tetangga', 'pacar', 'bos', 'atasan', 'rekan', 'sahabat', 'uang', 'duit',
    'dana', 'saudara', 'om', 'tante', 'paman', 'bibi', 'karyawan', 'anak',
  };

  static int _meIndex(List<String> t, int from, int to) {
    for (var i = from; i < to && i < t.length; i++) {
      if (_me.contains(t[i]) && !(i > 0 && _possessed.contains(t[i - 1]))) {
        return i;
      }
    }
    return -1;
  }

  /// Ada "aku" tak jauh sesudah [i]? Kata tugas dilewati; berhenti di
  /// kata kerja lain atau setelah [window] kata biasa.
  static bool _meAfter(List<String> t, int i, {int window = 3}) {
    var seen = 0;
    for (var j = i + 1; j < t.length && seen <= window; j++) {
      if (_me.contains(t[j])) return true;
      if (_prep.contains(t[j]) || _stop.contains(t[j])) continue;
      if (_isVerb(t[j])) return false;
      seen++;
    }
    return false;
  }

  /// "bayar minggu depan" / "janji bayar" = rencana, bukan pembayaran.
  static bool _planned(List<String> t, int p) {
    for (var j = p - 2; j <= p + 3; j++) {
      if (j < 0 || j >= t.length || j == p) continue;
      if (_future.contains(t[j])) return true;
    }
    return false;
  }

  static final _using = RegExp(r'\b(?:pakai|pake|pakek|pk|via|lewat)\b');
  static final _credit = RegExp(r'\b(?:ditalang\w*|ngebon|nunggak)\b');

  /// Seperti [parse], dan mengenali rekeningnya:
  /// "Andi utang ke saya 50rb BCA", "bayar utang ke Budi 50rb pakai BCA".
  static DebtIntent? parseWithAccounts(
      String input, List<(String, String)> accounts) {
    final d = parse(input);
    if (d == null) return null;
    final text = SpokenText.normalize(input.trim());
    final noCash = !d.payment &&
        d.kind == DebtKind.utang &&
        _credit.hasMatch(text.toLowerCase());
    DebtIntent use(DebtIntent x, [String? id]) =>
        DebtIntent(x.kind, x.person, x.amount ?? d.amount,
            payment: x.payment, accountId: id, noCash: noCash);
    final acc = AccountWords.pick(text, AccountWords.withCash(accounts));
    if (acc == null) return use(d);
    // Baca ulang tanpa nama rekening supaya "BCA" tidak dikira nama orang.
    final rest = parse(text.replaceRange(acc.start, acc.end, ' '));
    if (rest == null || rest.payment != d.payment) return use(d);
    // Tanpa kata itu tidak ada nama lagi: berarti dia pihaknya, bukan
    // rekeningnya ("pinjam ke BCA 1 juta", "utang mama" dan ada kantong Mama).
    if (rest.person.isEmpty &&
        d.person.isNotEmpty &&
        !_using.hasMatch(text.substring(acc.start, acc.coreStart).toLowerCase())) {
      return use(d);
    }
    return use(rest, acc.id);
  }

  static DebtIntent? parse(String input) {
    final t = _tokens(input);
    if (t.isEmpty) return null;
    final amount = QuickParser.parse(input).amount;
    final explicit = _explicitName(t);
    String person(String? preferred) =>
        explicit ?? preferred ?? _name(t) ?? '';
    final hasOwe = t.any((w) => _owe.contains(w) || w == 'piutang');

    // ---- Pembayaran pasif: "utangnya Rina udah dicicil 100rb" ----
    final pp = t.indexWhere(_passivePay.contains);
    if (pp >= 0 && !_planned(t, pp) && (hasOwe || t.contains('udah') || t.contains('sudah'))) {
      final kind = _meIndex(t, 0, pp) >= 0 ? DebtKind.utang : DebtKind.piutang;
      return DebtIntent(kind, person(_name(t.sublist(0, pp)) ?? _name(t.sublist(pp + 1))),
          amount, payment: true);
    }

    // ---- Pembayaran (butuh konteks utang atau kata "balikin/lunas") ----
    final p = t.indexWhere(_pay.contains);
    if (p >= 0 && (hasOwe || _returnWords.contains(t[p])) && !_planned(t, p)) {
      final left = t.sublist(0, p);
      final right = t.sublist(p + 1);
      final meLeft = _meIndex(t, 0, p) >= 0;
      // "cicil hp 300rb", "nyicil motor": barang, bukan membayar utang orang.
      if (!hasOwe &&
          explicit == null &&
          t[p].contains('cicil') &&
          (right.isEmpty || _things.contains(right.first) || _name(right) == null)) {
        return null;
      }
      final DebtKind kind;
      String? who;
      if (meLeft) {
        kind = DebtKind.utang; // aku yang bayar
        who = _name(right) ?? _name(left);
      } else if (_meAfter(t, p, window: 6) || right.any(_me.contains)) {
        kind = DebtKind.piutang; // dibayar ke aku
        who = _name(left) ?? _name(right);
      } else if (_name(left) != null) {
        kind = DebtKind.piutang;
        who = _name(left);
      } else {
        kind = DebtKind.utang;
        who = _name(right);
      }
      return DebtIntent(kind, person(who), amount, payment: true);
    }

    // ---- "piutang Andi 50rb" ----
    final pi = t.indexOf('piutang');
    if (pi >= 0) {
      return DebtIntent(DebtKind.piutang,
          person(_name(t.sublist(pi + 1)) ?? _name(t.sublist(0, pi))), amount);
    }

    // ---- "saya dipinjami Andi" / "ditalangin Andi" -> aku berutang ----
    final pl = t.indexWhere(_passiveLend.contains);
    if (pl >= 0) {
      final meLeft = _meIndex(t, 0, pl) >= 0;
      final who = _name(t.sublist(pl + 1)) ?? _name(t.sublist(0, pl));
      // "Andi saya pinjami" jarang; anggap subjek kalimat = penerima
      return DebtIntent(meLeft || _name(t.sublist(0, pl)) == null
          ? DebtKind.utang
          : DebtKind.piutang, person(who), amount);
    }

    // ---- "uang saya dipinjam Andi" -> Andi berutang ke aku ----
    final po = t.indexWhere(_passiveOwe.contains);
    if (po >= 0) {
      final who = _name(t.sublist(po + 1)) ?? _name(t.sublist(0, po));
      return DebtIntent(DebtKind.piutang, person(who), amount);
    }

    // ---- meminjamkan: "pinjemin Andi", "kasih pinjam Andi", "Andi minjemin saya" ----
    var l = t.indexWhere(_lend.contains);
    if (l < 0) {
      for (var i = 0; i + 1 < t.length; i++) {
        if (_give.contains(t[i]) && (_owe.contains(t[i + 1]))) {
          l = i + 1;
          break;
        }
      }
    }
    if (l >= 0) {
      if (_meAfter(t, l)) {
        return DebtIntent(DebtKind.utang, person(_name(t.sublist(0, l))), amount);
      }
      final right = t.sublist(l + 1);
      return DebtIntent(DebtKind.piutang,
          person(_name(right) ?? _name(t.sublist(0, l))), amount);
    }

    // ---- berutang / meminjam ----
    final k = t.indexWhere(_owe.contains);
    if (k >= 0) {
      final left = t.sublist(0, k);
      final right = t.sublist(k + 1);
      final leftName = _name(left);
      final rightName = _name(right);
      if (_meAfter(t, k, window: 5)) {
        // "Andi utang ke saya", "ada orang pinjam duit aku"
        return DebtIntent(DebtKind.piutang, person(leftName ?? rightName), amount);
      }
      final me = _meIndex(t, 0, k);
      if (me >= 0) {
        // "saya utang ke Andi", "aku punya utang sama Andi"
        return DebtIntent(DebtKind.utang, person(rightName ?? leftName), amount);
      }
      if (t[k] == 'kasbon' || t[k] == 'ngebon') {
        return DebtIntent(DebtKind.utang, person(rightName ?? leftName), amount);
      }
      if (leftName != null && rightName == null) {
        // "Andi ngutang 50rb"
        return DebtIntent(DebtKind.piutang, person(leftName), amount);
      }
      // "utang Andi 50rb", "pinjam ke Andi"
      return DebtIntent(DebtKind.utang, person(rightName ?? leftName), amount);
    }

    // ---- "kasih Andi 50rb nanti dibalikin" ----
    final g = t.indexWhere(_give.contains);
    if (g >= 0 && t.any(_willReturn.contains)) {
      final meAfter = _meAfter(t, g);
      final who = meAfter ? _name(t.sublist(0, g)) : (_name(t.sublist(g + 1)) ?? _name(t.sublist(0, g)));
      return DebtIntent(meAfter ? DebtKind.utang : DebtKind.piutang, person(who), amount);
    }
    return null;
  }

  /// Cocokkan nama hasil suara dengan nama yang sudah ada (mis. "Andy" ->
  /// "Andi"); null bila tidak ada yang mirip.
  static String? closestName(String name, Iterable<String> existing) {
    final n = name.trim().toLowerCase();
    if (n.isEmpty) return null;
    String? best;
    var bestD = 99;
    for (final e in existing) {
      final x = e.trim().toLowerCase();
      if (x == n) return e;
      final d = _lev(n, x);
      final limit = n.length >= 6 ? 2 : (n.length >= 3 ? 1 : 0);
      if (d <= limit && d < bestD) {
        best = e;
        bestD = d;
      } else if (x.split(' ').first == n || n.split(' ').first == x) {
        if (bestD > 1) {
          best = e;
          bestD = 1;
        }
      }
    }
    return best;
  }

  static int _lev(String a, String b) {
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final c = a[i - 1] == b[j - 1] ? 0 : 1;
        cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + c].reduce((x, y) => x < y ? x : y);
      }
      prev = cur;
    }
    return prev[b.length];
  }
}

/// Untuk pembayaran: bila orang itu hanya punya catatan satu arah,
/// pakai arah itu (mis. "utang Andi udah lunas").
DebtKind resolvePaymentKind(List<Debt> all, String person, DebtKind guess) {
  final k = Debt.key(person);
  final kinds = {
    for (final d in all)
      if (!d.settled && Debt.key(d.person) == k) d.kind,
  };
  return kinds.length == 1 ? kinds.first : guess;
}
