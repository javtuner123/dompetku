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
  const QuickParse(
      {this.amount,
      required this.type,
      required this.category,
      required this.note,
      required this.expenseCategory,
      required this.incomeCategory,
      this.accountId,
      this.typeDetected = false});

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
      'service', 'servis kendaraan', 'service kendaraan', 'tune up', 'turun mesin',
      'sparepart', 'spare part', 'onderdil', 'aki', 'kampas rem', 'rem',
      'tambal ban', 'ganti ban', 'velg', 'helm', 'spion', 'stnk', 'pajak motor',
      'pajak mobil', 'pajak kendaraan', 'perpanjang sim', 'bikin sim', 'tilang',
      'derek', 'cuci kendaraan', 'steam motor', 'salon mobil',
    ],
    'makan': [
      'makan', 'sarapan', 'makan siang', 'makan malam', 'nasi', 'ayam',
      'bakso', 'mie', 'mi ayam', 'soto', 'warteg', 'padang', 'gofood',
      'grabfood', 'shopeefood', 'resto', 'restoran', 'lunch', 'dinner',
      'breakfast', 'sate', 'pecel', 'martabak', 'pizza', 'burger', 'mcd',
      'kfc', 'katering', 'catering', 'lauk', 'sayur', 'beras', 'telur',
      'buah', 'seafood', 'geprek', 'nasgor', 'nasi goreng', 'rendang',
    ],
    'kopi': [
      'kopi', 'coffee', 'starbucks', 'janji jiwa', 'kopi kenangan', 'latte',
      'boba', 'es teh', 'teh', 'jajan', 'snack', 'cemilan', 'camilan',
      'gorengan', 'roti', 'kue', 'es krim', 'chatime', 'mixue', 'minum',
    ],
    'belanja': [
      'belanja', 'shopee', 'tokopedia', 'lazada', 'tiktok shop', 'blibli',
      'indomaret', 'alfamart', 'supermarket', 'minimarket', 'baju', 'kaos',
      'celana', 'sepatu', 'sandal', 'tas', 'jaket', 'skincare', 'kosmetik',
      'makeup', 'sabun', 'sampo', 'shampo', 'odol', 'detergen', 'tisu',
      'perabot', 'elektronik', 'charger', 'casing', 'headset',
    ],
    'tagihan': [
      'listrik', 'pln', 'token listrik', 'token', 'pdam', 'air pdam', 'wifi',
      'internet', 'indihome', 'pulsa', 'kuota', 'paket data', 'bpjs',
      'cicilan', 'kredit', 'angsuran', 'paylater', 'kos', 'kost', 'sewa',
      'kontrakan', 'asuransi', 'pajak', 'iuran', 'gas', 'elpiji', 'lpg',
      'galon', 'tagihan', 'laundry',
    ],
    'hiburan': [
      'nonton', 'bioskop', 'cgv', 'xxi', 'netflix', 'spotify',
      'youtube premium', 'disney', 'game', 'top up', 'topup', 'steam',
      'konser', 'karaoke', 'liburan', 'wisata', 'hotel', 'staycation',
      'nongkrong', 'main', 'hiburan',
    ],
    'kesehatan': [
      'obat', 'apotek', 'apotik', 'dokter', 'rumah sakit', 'klinik',
      'vitamin', 'periksa', 'dokter gigi', 'cek darah', 'lab', 'masker',
      'gym', 'fitness', 'kesehatan',
    ],
    'pendidikan': [
      'buku', 'kursus', 'les', 'kuliah', 'spp', 'sekolah', 'ukt', 'seminar',
      'kelas', 'udemy', 'course', 'fotokopi', 'print', 'alat tulis',
      'pendidikan',
    ],
    'keluarga': [
      'orang tua', 'ortu', 'ibu', 'bapak', 'ayah', 'mama', 'papa', 'adik',
      'kakak', 'anak', 'istri', 'suami', 'keluarga', 'kado', 'hadiah',
      'sumbangan', 'zakat', 'sedekah', 'infaq', 'infak', 'kondangan',
      'amplop', 'arisan', 'donasi',
    ],
  };

  static const incomeKeywords = <String, List<String>>{
    'gaji': ['gaji', 'gajian', 'salary', 'thr', 'upah'],
    'freelance': [
      'freelance', 'proyek', 'project', 'fee', 'honor', 'klien', 'client',
      'job', 'side job', 'ngajar',
    ],
    'bonus': ['bonus', 'insentif', 'komisi', 'reward'],
    'investasi': [
      'dividen', 'bunga', 'investasi', 'saham', 'reksadana', 'profit',
      'cuan', 'untung', 'crypto', 'kripto',
    ],
    'masuk_lain': [
      'refund', 'cashback', 'jual', 'jualan', 'penjualan', 'pemasukan',
      'kembalian', 'pinjaman masuk',
    ],
  };

  /// Kata kerja "memberi / membayar" -> pengeluaran, mengalahkan kata benda
  /// pemasukan ("bonus kasih orang" = pengeluaran). Nilai = kategori cadangan
  /// bila tidak ada kata benda lain yang cocok ('' = lainnya).
  static const expenseVerbs = <String, String>{
    'kasih': 'keluarga', 'ngasih': 'keluarga', 'kasih ke': 'keluarga',
    'memberi': 'keluarga', 'beri': 'keluarga', 'kasi': 'keluarga',
    'sumbang': 'keluarga', 'nyumbang': 'keluarga', 'traktir': 'makan',
    'nraktir': 'makan', 'bayar': '', 'bayarin': '', 'beli': '', 'beliin': '',
    'transfer ke': '', 'tf ke': '', 'kirim ke': '', 'keluar': '', 'pinjamkan': '',
    'minjemin': '', 'top up ke': '',
  };

  /// Kata kerja "menerima" -> pemasukan.
  static const incomeVerbs = <String>[
    'dapat', 'dapet', 'terima', 'diterima', 'nerima', 'dikasih', 'dikasi',
    'diberi', 'dikirim', 'ditransfer', 'transfer masuk', 'tf masuk', 'cair',
    'dibayar', 'dibayarin', 'ditraktir',
  ];

  // angka (+ desimal/pemisah ribuan) diikuti satuan opsional
  static final _amountRe = RegExp(
      r'(rp\.?\s*)?(\d+(?:[.,]\d+)*)\s*(ribu|rb|k|juta|jt|miliar|m)?(?![a-z])',
      caseSensitive: false);

  /// [accounts]: (id, nama) rekening milik user, untuk dikenali di kalimat.
  static QuickParse parse(String input,
      {TxType defaultType = TxType.expense,
      List<(String, String)> accounts = const []}) {
    var text = input.trim();

    // ---- Rekening: nama terpanjang yang muncul sebagai kata utuh ----
    String? accountId;
    final byLen = [...accounts]..sort((a, b) => b.$2.length.compareTo(a.$2.length));
    for (final (id, name) in byLen) {
      final n = name.trim().toLowerCase();
      if (n.isEmpty) continue;
      final m = RegExp(
              '(?:\\b(?:pakai|pake|via|dari|lewat|ke|di)\\s+)?(?<![a-z0-9])${RegExp.escape(n)}(?![a-z0-9])')
          .firstMatch(text.toLowerCase());
      if (m == null) continue;
      accountId = id;
      text = '${text.substring(0, m.start)} ${text.substring(m.end)}'.trim();
      break;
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
    if (amount != null && (amount <= 0 || amount > 1000000000000)) amount = null;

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
    final ev = _match(lower, {for (final e in expenseVerbs.keys) e: [e]});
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
    final expenseCategory =
        exp?.key ?? (verbCat.isEmpty ? 'lainnya' : verbCat);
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
        typeDetected: typeDetected);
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
      String lower, Map<String, List<String>> dict) {
    ({String key, int pos, int len})? best;
    for (final e in dict.entries) {
      for (final kw in e.value) {
        final m = RegExp('(?<![a-z])${RegExp.escape(kw)}(?![a-z])').firstMatch(lower);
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
