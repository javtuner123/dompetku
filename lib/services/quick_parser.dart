import '../data/models.dart';

/// Hasil membaca kalimat bebas, mis. "Isi bensin 500 rb".
class QuickParse {
  final int? amount;
  final TxType type;
  final String category;
  final String note;
  final bool typeDetected; // tipe ditentukan oleh kata kunci (mis. "gaji")
  /// Tebakan kategori untuk masing-masing jenis, dipakai saat user
  /// memilih jenis secara manual.
  final String expenseCategory;
  final String incomeCategory;

  /// Rekening yang disebut di kalimat (mis. "kopi 25rb gopay"), atau null.
  final String? accountId;
  const QuickParse({
    this.amount,
    required this.type,
    required this.category,
    required this.note,
    required this.expenseCategory,
    required this.incomeCategory,
    this.accountId,
    this.typeDetected = false,
  });

  String categoryFor(TxType t) =>
      t == TxType.income ? incomeCategory : expenseCategory;
}

/// Pengurai kalimat transaksi berbahasa Indonesia — offline & instan.
///
/// PENTING: kamus & aturan yang sama ada di
/// android/.../QuickParser.kt (pop-up shortcut). Ubah keduanya bersamaan.
class QuickParser {
  static const expenseKeywords = <String, List<String>>{
    'transport': [
      'isi bensin', 'bensin', 'pertalite', 'pertamax', 'solar', 'bbm', 'spbu',
      'parkir', 'tol', 'e-toll', 'etoll', 'ojol', 'ojek', 'gojek', 'goride',
      'gocar', 'grab', 'grabbike', 'grabcar', 'maxim', 'indriver', 'taksi',
      'taxi', 'bus', 'busway', 'transjakarta', 'krl', 'mrt', 'lrt', 'kereta',
      'commuter', 'angkot', 'pesawat', 'tiket pesawat', 'travel', 'bengkel',
      'servis motor', 'service motor', 'servis mobil', 'ganti oli', 'oli',
      'cuci motor', 'cuci mobil', 'ban', 'transport',
      // kendaraan & perawatannya
      'kendaraan', 'mobil', 'motor', 'sepeda motor', 'sepeda', 'servis',
      'service',
      'servis kendaraan',
      'service kendaraan',
      'tune up',
      'turun mesin',
      'sparepart', 'spare part', 'onderdil', 'aki', 'kampas rem', 'rem',
      'tambal ban', 'ganti ban', 'velg', 'helm', 'spion', 'stnk', 'pajak motor',
      'pajak mobil', 'pajak kendaraan', 'perpanjang sim', 'bikin sim', 'tilang',
      'derek', 'cuci kendaraan', 'steam motor', 'salon mobil',
    ],
    'makan': [
      'makan',
      'sarapan',
      'makan siang',
      'makan malam',
      'nasi',
      'ayam',
      'bakso',
      'mie',
      'mi ayam',
      'soto',
      'warteg',
      'padang',
      'gofood',
      'grabfood',
      'shopeefood',
      'resto',
      'restoran',
      'lunch',
      'dinner',
      'breakfast',
      'sate',
      'pecel',
      'martabak',
      'pizza',
      'burger',
      'mcd',
      'kfc',
      'katering',
      'catering',
      'lauk',
      'sayur',
      'beras',
      'telur',
      'buah',
      'seafood',
      'geprek',
      'nasgor',
      'nasi goreng',
      'rendang',
    ],
    'kopi': [
      'kopi',
      'coffee',
      'starbucks',
      'janji jiwa',
      'kopi kenangan',
      'latte',
      'boba',
      'es teh',
      'teh',
      'jajan',
      'snack',
      'cemilan',
      'camilan',
      'gorengan',
      'roti',
      'kue',
      'es krim',
      'chatime',
      'mixue',
      'minum',
    ],
    'belanja': [
      'belanja',
      'shopee',
      'tokopedia',
      'lazada',
      'tiktok shop',
      'blibli',
      'indomaret',
      'alfamart',
      'supermarket',
      'minimarket',
      'baju',
      'kaos',
      'celana',
      'sepatu',
      'sandal',
      'tas',
      'jaket',
      'skincare',
      'kosmetik',
      'makeup',
      'sabun',
      'sampo',
      'shampo',
      'odol',
      'detergen',
      'tisu',
      'perabot',
      'elektronik',
      'charger',
      'casing',
      'headset',
    ],
    'tagihan': [
      'listrik',
      'pln',
      'token listrik',
      'token',
      'pdam',
      'air pdam',
      'wifi',
      'internet',
      'indihome',
      'pulsa',
      'kuota',
      'paket data',
      'bpjs',
      'cicilan',
      'kredit',
      'angsuran',
      'paylater',
      'kos',
      'kost',
      'sewa',
      'kontrakan',
      'asuransi',
      'pajak',
      'iuran',
      'gas',
      'elpiji',
      'lpg',
      'galon',
      'tagihan',
      'laundry',
    ],
    'hiburan': [
      'nonton',
      'bioskop',
      'cgv',
      'xxi',
      'netflix',
      'spotify',
      'youtube premium',
      'disney',
      'game',
      'top up',
      'topup',
      'steam',
      'konser',
      'karaoke',
      'liburan',
      'wisata',
      'hotel',
      'staycation',
      'nongkrong',
      'main',
      'hiburan',
    ],
    'kesehatan': [
      'obat',
      'apotek',
      'apotik',
      'dokter',
      'rumah sakit',
      'klinik',
      'vitamin',
      'periksa',
      'dokter gigi',
      'cek darah',
      'lab',
      'masker',
      'gym',
      'fitness',
      'kesehatan',
    ],
    'pendidikan': [
      'buku',
      'kursus',
      'les',
      'kuliah',
      'spp',
      'sekolah',
      'ukt',
      'seminar',
      'kelas',
      'udemy',
      'course',
      'fotokopi',
      'print',
      'alat tulis',
      'pendidikan',
    ],
    'keluarga': [
      'orang tua',
      'ortu',
      'ibu',
      'bapak',
      'ayah',
      'mama',
      'papa',
      'adik',
      'kakak',
      'anak',
      'istri',
      'suami',
      'keluarga',
      'kado',
      'hadiah',
      'sumbangan',
      'zakat',
      'sedekah',
      'infaq',
      'infak',
      'kondangan',
      'amplop',
      'arisan',
      'donasi',
    ],
  };

  static const incomeKeywords = <String, List<String>>{
    'gaji': ['gaji', 'gajian', 'salary', 'thr', 'upah'],
    'freelance': [
      'freelance',
      'proyek',
      'project',
      'fee',
      'honor',
      'klien',
      'client',
      'job',
      'side job',
      'ngajar',
    ],
    'bonus': ['bonus', 'insentif', 'komisi', 'reward'],
    'investasi': [
      'dividen',
      'bunga',
      'investasi',
      'saham',
      'reksadana',
      'profit',
      'cuan',
      'untung',
      'crypto',
      'kripto',
    ],
    'masuk_lain': [
      'refund',
      'cashback',
      'jual',
      'jualan',
      'penjualan',
      'pemasukan',
      'kembalian',
      'pinjaman masuk',
    ],
  };

  /// Kata kerja "memberi / membayar" -> pengeluaran, mengalahkan kata benda
  /// pemasukan ("bonus kasih orang" = pengeluaran). Nilai = kategori cadangan
  /// bila tidak ada kata benda lain yang cocok ('' = lainnya).
  static const expenseVerbs = <String, String>{
    'kasih': 'keluarga',
    'ngasih': 'keluarga',
    'kasih ke': 'keluarga',
    'memberi': 'keluarga',
    'beri': 'keluarga',
    'kasi': 'keluarga',
    'sumbang': 'keluarga',
    'nyumbang': 'keluarga',
    'traktir': 'makan',
    'nraktir': 'makan',
    'bayar': '',
    'bayarin': '',
    'beli': '',
    'beliin': '',
    'transfer ke': '',
    'tf ke': '',
    'kirim ke': '',
    'keluar': '',
    'pinjamkan': '',
    'minjemin': '',
    'top up ke': '',
  };

  /// Kata kerja "menerima" -> pemasukan.
  static const incomeVerbs = <String>[
    'dapat',
    'dapet',
    'terima',
    'diterima',
    'nerima',
    'dikasih',
    'dikasi',
    'diberi',
    'dikirim',
    'ditransfer',
    'transfer masuk',
    'tf masuk',
    'cair',
    'dibayar',
    'dibayarin',
    'ditraktir',
  ];

  // angka (+ desimal/pemisah ribuan) diikuti satuan opsional
  static final _amountRe = RegExp(
    r'(rp\.?\s*)?(\d+(?:[.,]\d+)*)\s*(ribu|rb|k|juta|jt|miliar|m)?(?![a-z])',
    caseSensitive: false,
  );

  /// [accounts]: (id, nama) rekening milik user, untuk dikenali di kalimat.
  static QuickParse parse(
    String input, {
    TxType defaultType = TxType.expense,
    List<(String, String)> accounts = const [],
  }) {
    var text = SpokenText.normalize(input.trim());

    // ---- Rekening: nama lengkap, atau kata khasnya ("mandiri" untuk
    // "Bank Mandiri"), yang muncul sebagai kata utuh ----
    String? accountId;
    final found = findAccount(text, accounts);
    if (found != null) {
      accountId = found.id;
      text = '${text.substring(0, found.start)} ${text.substring(found.end)}'.trim();
    }
    final lower = text.toLowerCase();

    // ---- Nominal ----
    int? amount;
    Match? used;
    final matches = _amountRe.allMatches(lower).toList();
    for (final m in matches) {
      if (m.group(1) != null || m.group(3) != null) {
        amount = _value(m.group(2)!, m.group(3));
        used = m;
        break;
      }
    }
    if (amount == null) {
      // tanpa satuan: ambil angka terbesar (>= 100), mis. "makan 25000"
      for (final m in matches) {
        final v = _value(m.group(2)!, null);
        if (v != null && v >= 100 && (amount == null || v > amount)) {
          amount = v;
          used = m;
        }
      }
    }
    if (amount != null && (amount <= 0 || amount > 1000000000000)) {
      amount = null;
    }

    // ---- Tipe & kategori ----
    var type = defaultType;
    var typeDetected = false;
    if (lower.startsWith('+')) {
      type = TxType.income;
      typeDetected = true;
    } else if (lower.startsWith('-')) {
      type = TxType.expense;
      typeDetected = true;
    }
    final inc = _match(lower, incomeKeywords);
    final exp = _match(lower, expenseKeywords);
    final ev = _match(lower, {
      for (final e in expenseVerbs.keys) e: [e],
    });
    final iv = _match(lower, {'v': incomeVerbs});
    if (!typeDetected) {
      TxType? t;
      if (ev != null || iv != null) {
        // kata kerja lebih kuat dari kata benda; jika keduanya ada, yang
        // muncul lebih dulu menang ("dikasih ... lalu kasih" jarang).
        t = (ev != null && (iv == null || ev.pos < iv.pos))
            ? TxType.expense
            : TxType.income;
      } else if (inc != null && (exp == null || inc.pos <= exp.pos)) {
        t = TxType.income;
      } else if (exp != null) {
        t = TxType.expense;
      }
      if (t != null) {
        type = t;
        typeDetected = true;
      }
    }
    final verbCat = ev == null ? '' : expenseVerbs[ev.key]!;
    final expenseCategory = exp?.key ?? (verbCat.isEmpty ? 'lainnya' : verbCat);
    final incomeCategory = inc?.key ?? 'masuk_lain';
    final category = type == TxType.income ? incomeCategory : expenseCategory;

    // ---- Catatan: teks tanpa nominal ----
    var note = used == null
        ? text
        : (text.substring(0, used.start) + text.substring(used.end));
    note = note
        .replaceAll(RegExp(r'^[+\-]\s*'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'\s+([,.])'), r'$1')
        .trim()
        .replaceAll(RegExp(r'[,.\-:]+$'), '')
        .trim();
    if (note.isNotEmpty) note = note[0].toUpperCase() + note.substring(1);
    if (note.length > 60) note = note.substring(0, 60);

    return QuickParse(
      amount: amount,
      type: type,
      category: category,
      note: note,
      expenseCategory: expenseCategory,
      incomeCategory: incomeCategory,
      accountId: accountId,
      typeDetected: typeDetected,
    );
  }

  /// Beberapa transaksi dalam satu kalimat (mis. dari voice note):
  /// "kopi 20 ribu terus dapat bonus 500 ribu" -> 2 transaksi.
  /// Potongan tanpa nominal digabung ke tetangganya, jadi
  /// "makan sama teman 50 ribu" tetap 1 transaksi.
  // Kata umum di nama rekening yang tidak khas (tidak dipakai sendirian).
  static const _genericAccWords = {
    'bank', 'rekening', 'rek', 'tabungan', 'utama', 'pribadi', 'gaji', 'akun',
    'kartu', 'debit', 'kredit', 'saving', 'savings', 'payroll', 'my', 'ku',
    'saya', 'dan', 'digital', 'syariah', 'mobile', 'm', 'wallet', 'e',
    'pay', 'card', 'account', 'tahapan', 'harian', 'biasa', 'baru', 'lama',
  };
  static const _cashWords = {'tunai', 'cash', 'dompet', 'kontan'};

  /// Sebutan rekening -> id. Kata yang dimiliki >1 rekening dilewati.
  static List<(String, String)> accountAliases(List<(String, String)> accounts) {
    final out = <(String, String)>[];
    final wordOwners = <String, Set<String>>{};
    for (final (id, name) in accounts) {
      final n = name.trim().toLowerCase();
      if (n.isEmpty) continue;
      out.add((id, n));
      final joined = n.replaceAll(RegExp(r'[\s_-]+'), '');
      if (joined != n && joined.length >= 3) out.add((id, joined)); // "go pay"
      final words = n.split(RegExp(r'[^a-z0-9]+')).where((w) => w.length >= 3 &&
          !_genericAccWords.contains(w));
      for (final w in words) {
        (wordOwners[w] ??= {}).add(id);
      }
      if (n.split(RegExp(r'[^a-z0-9]+')).any(_cashWords.contains)) {
        for (final w in _cashWords) {
          (wordOwners[w] ??= {}).add(id);
        }
      }
    }
    for (final e in wordOwners.entries) {
      if (e.value.length == 1) out.add((e.value.first, e.key));
    }
    // sebutan terpanjang dicoba dulu
    out.sort((a, b) => b.$2.length.compareTo(a.$2.length));
    return out;
  }

  /// Cari rekening yang disebut di [text] (beserta "pakai/via/dari ...").
  static ({String id, int start, int end})? findAccount(
      String text, List<(String, String)> accounts) {
    final lower = text.toLowerCase();
    // ucapan sering dipisah: "go pay", "shopee pay", "b c a"
    for (final (id, alias) in accountAliases(accounts)) {
      final pattern = alias.length <= 10 && !alias.contains(' ')
          ? alias.split('').map(RegExp.escape).join(r'\s?')
          : RegExp.escape(alias).replaceAll(' ', r'\s*');
      final m = RegExp(
        '(?:\\b(?:pakai|pake|via|dari|lewat|ke|di|rekening|rek|bank)\\s+)*(?<![a-z0-9])$pattern(?![a-z0-9])',
      ).firstMatch(lower);
      if (m != null) return (id: id, start: m.start, end: m.end);
    }
    return null;
  }

  static List<QuickParse> parseMany(
    String input, {
    TxType defaultType = TxType.expense,
    List<(String, String)> accounts = const [],
  }) {
    final pieces = SpokenText.split(
      SpokenText.normalize(input.trim()),
      (t) =>
          parse(t, defaultType: defaultType, accounts: accounts).amount != null,
    );
    return [
      for (final p in pieces)
        for (final q in _splitByAmounts(p, accounts))
          parse(q, defaultType: defaultType, accounts: accounts),
    ];
  }

  /// Suara tidak punya koma: "sarapan 10rb bca makan siang 20rb mandiri".
  /// Potong setelah tiap nominal (beserta rekening yang menyusul langsung).
  static List<String> _splitByAmounts(
      String text, List<(String, String)> accounts) {
    final lower = text.toLowerCase();
    final amts = [
      for (final m in _amountRe.allMatches(lower))
        if (m.group(1) != null ||
            m.group(3) != null ||
            (_value(m.group(2)!, null) ?? 0) >= 1000)
          m,
    ];
    if (amts.length < 2) return [text];
    final cuts = <int>[];
    var segStart = 0;
    for (var i = 0; i < amts.length - 1; i++) {
      var cut = amts[i].end;
      // rekening tepat sesudah nominal ikut transaksi ini, kecuali
      // transaksi ini sudah menyebut rekening sendiri.
      final hasAcc = findAccount(text.substring(segStart, cut), accounts) != null;
      if (!hasAcc) {
        final rest = text.substring(cut, amts[i + 1].start);
        final acc = findAccount(rest, accounts);
        if (acc != null && rest.substring(0, acc.start).trim().isEmpty) {
          cut += acc.end;
        }
      }
      // harus ada kata (bukan cuma rekening) sebelum nominal berikutnya
      final between = text.substring(cut, amts[i + 1].start);
      if (!RegExp(r'[a-zA-Z]{2,}').hasMatch(between)) continue;
      cuts.add(cut);
      segStart = cut;
    }
    if (cuts.isEmpty) return [text];
    final out = <String>[];
    var last = 0;
    for (final c in cuts) {
      out.add(text.substring(last, c).trim());
      last = c;
    }
    out.add(text.substring(last).trim());
    return out..removeWhere((x) => x.isEmpty);
  }

  static int? _value(String num, String? unit) {
    final u = unit?.toLowerCase();
    final mult = switch (u) {
      'ribu' || 'rb' || 'k' => 1000,
      'juta' || 'jt' => 1000000,
      'miliar' || 'm' => 1000000000,
      _ => 1,
    };
    double? v;
    if (mult == 1) {
      // "25.000" / "25,000" / "25000" -> pemisah ribuan
      v = double.tryParse(num.replaceAll(RegExp(r'[.,]'), ''));
    } else {
      // "1,5jt" / "1.5 juta" -> desimal; "1.500rb" -> ribuan
      final parts = num.split(RegExp(r'[.,]'));
      if (parts.length == 2 && parts[1].length != 3) {
        v = double.tryParse('${parts[0]}.${parts[1]}');
      } else {
        v = double.tryParse(num.replaceAll(RegExp(r'[.,]'), ''));
      }
    }
    if (v == null) return null;
    return (v * mult).round();
  }

  static ({String key, int pos})? _match(
    String lower,
    Map<String, List<String>> dict,
  ) {
    ({String key, int pos, int len})? best;
    for (final e in dict.entries) {
      for (final kw in e.value) {
        final m = RegExp('(?<![a-z])${RegExp.escape(kw)}(?![a-z])')
            .firstMatch(lower);
        if (m == null) continue;
        // paling awal menang; jika sama, kata kunci terpanjang (lebih spesifik)
        if (best == null ||
            m.start < best.pos ||
            (m.start == best.pos && kw.length > best.len)) {
          best = (key: e.key, pos: m.start, len: kw.length);
        }
      }
    }
    return best == null ? null : (key: best.key, pos: best.pos);
  }
}

/// Merapikan teks hasil ucapan: angka yang dieja ("dua puluh lima ribu",
/// "satu setengah juta", "1 juta 500 ribu") menjadi digit, dan memecah
/// kalimat berisi beberapa transaksi.
///
/// PENTING: logika yang sama ada di android/.../SpokenText.kt (shortcut).
class SpokenText {
  static const _digits = <String, int>{
    'nol': 0,
    'satu': 1,
    'dua': 2,
    'tiga': 3,
    'empat': 4,
    'lima': 5,
    'enam': 6,
    'tujuh': 7,
    'delapan': 8,
    'sembilan': 9,
  };
  static const _big = <String, int>{
    'ribu': 1000,
    'juta': 1000000,
    'miliar': 1000000000,
    'milyar': 1000000000,
  };
  static const _words = {
    ..._digitsKeys,
    'sepuluh',
    'sebelas',
    'belas',
    'puluh',
    'ratus',
    'seratus',
    'seribu',
    'sejuta',
    'setengah',
    'ribu',
    'juta',
    'miliar',
    'milyar',
  };
  static const _digitsKeys = {
    'nol',
    'satu',
    'dua',
    'tiga',
    'empat',
    'lima',
    'enam',
    'tujuh',
    'delapan',
    'sembilan',
  };
  static final _numTok = RegExp(r'^\d+(?:[.,]\d+)?$');

  static String normalize(String input) {
    if (input.isEmpty) return input;
    final toks = RegExp(r'\S+').allMatches(input).toList();
    final out = StringBuffer();
    var last = 0;
    var i = 0;
    while (i < toks.length) {
      // runtun token angka berurutan
      var j = i;
      while (j < toks.length && _isNumTok(toks, j)) {
        j++;
      }
      if (j > i) {
        final run = [
          for (var k = i; k < j; k++) toks[k].group(0)!.toLowerCase(),
        ];
        final hasWord = run.any(
          (t) => _words.contains(t) && !_big.containsKey(t),
        );
        final bigCount = run.where(_big.containsKey).length;
        final v = (hasWord || bigCount >= 2) ? _value(run) : null;
        if (v != null) {
          out.write(input.substring(last, toks[i].start));
          out.write(v.toString());
          last = toks[j - 1].end;
        }
        i = j;
      } else {
        i++;
      }
    }
    out.write(input.substring(last));
    return out
        .toString()
        .replaceAll(RegExp(r'\s*\brupiah\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static bool _isNumTok(List<RegExpMatch> toks, int j) {
    final t = toks[j].group(0)!.toLowerCase();
    if (t == 'setengah') {
      // hanya angka bila diikuti ribu/juta/miliar ("setengah juta")
      return j + 1 < toks.length &&
          _big.containsKey(toks[j + 1].group(0)!.toLowerCase());
    }
    if (_words.contains(t)) return true;
    // angka polos ikut runtun bila bersebelahan dengan kata angka
    if (_numTok.hasMatch(t)) {
      bool word(int k) =>
          k >= 0 &&
          k < toks.length &&
          _words.contains(toks[k].group(0)!.toLowerCase());
      return word(j - 1) || word(j + 1);
    }
    return false;
  }

  /// Nilai runtun kata angka; null bila tidak masuk akal.
  static int? _value(List<String> run) {
    double total = 0, group = 0, small = 0;
    for (final t in run) {
      final d = _digits[t];
      if (d != null) {
        small += d;
      } else if (_numTok.hasMatch(t)) {
        final v =
            t.contains(',') ||
                (t.contains('.') && t.split('.').last.length != 3)
            ? double.tryParse(t.replaceAll(',', '.'))
            : double.tryParse(t.replaceAll(RegExp(r'[.,]'), ''));
        if (v == null) return null;
        small += v;
      } else if (t == 'sepuluh') {
        small += 10;
      } else if (t == 'sebelas') {
        small += 11;
      } else if (t == 'belas') {
        small += 10;
      } else if (t == 'puluh') {
        small = (small == 0 ? 1 : small) * 10;
      } else if (t == 'seratus') {
        group += 100;
      } else if (t == 'ratus') {
        group += (small == 0 ? 1 : small) * 100;
        small = 0;
      } else if (t == 'setengah') {
        small += 0.5;
      } else if (t == 'seribu') {
        total += 1000;
      } else if (t == 'sejuta') {
        total += 1000000;
      } else if (_big.containsKey(t)) {
        final g = group + small;
        total += (g == 0 ? 1 : g) * _big[t]!;
        group = 0;
        small = 0;
      }
    }
    final v = (total + group + small).round();
    return v > 0 ? v : null;
  }

  static final _sep = RegExp(
    r'\s*(?:,(?!\d)|;|\b(?:dan|terus|trus|lalu|sama|kemudian|habis itu|abis itu|plus|serta)\b)\s*',
    caseSensitive: false,
  );

  /// Memecah kalimat; [hasAmount] menilai apakah potongan punya nominal.
  static List<String> split(String text, bool Function(String) hasAmount) {
    final parts = <String>[];
    final seps = <String>[];
    var last = 0;
    for (final m in _sep.allMatches(text)) {
      parts.add(text.substring(last, m.start));
      seps.add(m.group(0)!);
      last = m.end;
    }
    parts.add(text.substring(last));
    if (parts.length == 1) return [text.trim()];

    // gabungkan potongan tanpa nominal ke potongan berikutnya (atau sebelumnya)
    final out = <String>[];
    var pending = '';
    for (var k = 0; k < parts.length; k++) {
      final cur = pending + parts[k];
      if (hasAmount(cur) || k == parts.length - 1) {
        if (!hasAmount(cur) && out.isNotEmpty) {
          out[out.length - 1] = out.last + seps[k - 1] + cur;
        } else {
          out.add(cur);
        }
        pending = '';
      } else {
        pending = cur + seps[k];
      }
    }
    return [for (final p in out) p.trim()]..removeWhere((p) => p.isEmpty);
  }
}
