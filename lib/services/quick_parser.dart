import '../data/models.dart';
import 'date_words.dart';
import 'learned_words.dart';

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

  /// Tanggal yang disebut (mis. "kemarin"), atau null.
  final DateTime? date;
  const QuickParse({
    this.amount,
    required this.type,
    required this.category,
    required this.note,
    required this.expenseCategory,
    required this.incomeCategory,
    this.accountId,
    this.typeDetected = false,
    this.date,
  });

  QuickParse withDate(DateTime? d) => QuickParse(
        amount: amount,
        type: type,
        category: category,
        note: note,
        expenseCategory: expenseCategory,
        incomeCategory: incomeCategory,
        accountId: accountId,
        typeDetected: typeDetected,
        date: d,
      );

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
      'bahan bakar', 'cas mobil', 'spklu', 'e-money', 'emoney', 'kartu tol',
      'flazz', 'brizzi', 'tapcash', 'blue bird', 'bluebird', 'gosend',
      'ongkos', 'damri', 'kapal', 'feri', 'ferry', 'bajaj', 'becak',
      'tiket kereta', 'tiket bus', 'tiket kapal', 'whoosh', 'bagasi',
      'rental mobil', 'sewa mobil', 'sewa motor', 'spooring', 'balancing',
      'tambal', 'jas hujan', 'parkiran',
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
      'warung', 'nasi padang', 'nasi uduk', 'nasi kuning', 'bubur', 'lontong',
      'ketoprak', 'gado gado', 'gado-gado', 'siomay', 'batagor', 'dimsum',
      'mie ayam', 'indomie', 'bakmi', 'kwetiau', 'bihun', 'pempek', 'rawon',
      'gudeg', 'sop', 'sup', 'ikan', 'daging', 'tahu', 'tempe', 'cabai',
      'cabe', 'bawang', 'minyak goreng', 'telor', 'bumbu', 'sambal', 'lele',
      'bebek', 'kebab', 'ramen', 'sushi', 'steak', 'bekal', 'buka puasa',
      'bukber', 'sahur', 'takjil', 'angkringan', 'food court', 'foodcourt',
      'kantin', 'hokben', 'richeese', 'solaria', 'sembako', 'pasar', 'dapur',
      'mcdonald', 'dominos', 'makanan',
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
      'ngopi', 'warkop', 'kafe', 'cafe', 'cappuccino', 'americano', 'matcha',
      'thai tea', 'jus', 'es buah', 'es jeruk', 'susu', 'air mineral',
      'air minum', 'aqua', 'minuman', 'donat', 'jco', 'dunkin', 'kopken',
      'seblak', 'cireng', 'cilok', 'pisang goreng', 'keripik', 'permen',
      'coklat', 'cokelat', 'cake', 'croissant', 'rokok', 'vape',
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
      'popok', 'pampers', 'tisu basah', 'pembalut', 'parfum', 'minyak wangi',
      'deodoran', 'sikat gigi', 'pasta gigi', 'sunscreen', 'lipstik', 'bedak',
      'kerudung', 'hijab', 'jilbab', 'gamis', 'kemeja', 'dress', 'daster',
      'topi', 'jam tangan', 'koper', 'ransel', 'kacamata', 'gelang', 'kalung',
      'cincin', 'perhiasan', 'handphone', 'hape', 'hp', 'laptop', 'mouse',
      'keyboard', 'kabel', 'powerbank', 'earphone', 'speaker', 'tv', 'kulkas',
      'mesin cuci', 'kipas angin', 'setrika', 'blender', 'rice cooker',
      'panci', 'ember', 'sapu', 'sprei', 'seprai', 'bantal', 'kasur', 'lemari',
      'meja', 'kursi', 'lampu', 'gorden', 'tanaman', 'semen', 'bahan bangunan',
      'renovasi', 'tukang', 'makanan kucing', 'makanan anjing', 'makanan ikan',
      'makanan burung', 'pasir kucing', 'kucing', 'anjing', 'grooming',
      'dokter hewan', 'mainan', 'paket', 'cod', 'ongkir', 'jne', 'jnt',
      'sicepat', 'anteraja', 'zalora', 'uniqlo', 'miniso', 'ikea', 'informa',
      'hypermart', 'superindo', 'transmart', 'potong rambut', 'cukur',
      'pangkas rambut', 'barbershop', 'salon', 'creambath', 'jahit', 'permak',
      'servis hp', 'service hp', 'servis laptop', 'service laptop',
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
      'bayar air', 'paket internet', 'telkomsel', 'smartfren', 'biznet',
      'first media', 'kpr', 'dp rumah', 'uang kos', 'kosan', 'ipl',
      'uang keamanan', 'uang kebersihan', 'sampah', 'pbb', 'pajak bumi',
      'admin', 'biaya admin', 'biaya transfer', 'denda', 'materai', 'meterai',
      'notaris', 'icloud', 'google one', 'langganan', 'domain', 'hosting',
      'canva', 'cuci baju', 'laundri', 'londri', 'servis ac', 'service ac',
      'cuci ac', 'spaylater', 'kredivo', 'akulaku', 'cicil', 'nyicil',
      'pinjol',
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
      'tiket', 'tiket konser', 'tiket masuk', 'tiket nonton', 'tiket bioskop',
      'vidio', 'viu', 'wetv', 'iqiyi', 'hbo', 'prime video', 'mobile legends',
      'diamond', 'robux', 'roblox', 'voucher game', 'playstation', 'billiard',
      'biliar', 'bowling', 'futsal', 'badminton', 'mini soccer', 'padel',
      'renang', 'camping', 'pantai', 'dufan', 'timezone', 'kebun binatang',
      'museum', 'villa', 'penginapan', 'airbnb', 'traveloka', 'oleh-oleh',
      'oleh oleh', 'komik', 'novel', 'mancing', 'hobi', 'pijat', 'pijit',
      'spa', 'refleksi',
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
      'berobat', 'rs', 'puskesmas', 'bidan', 'usg', 'imunisasi', 'vaksin',
      'tes lab', 'rontgen', 'rawat inap', 'operasi', 'behel', 'scaling',
      'cabut gigi', 'tambal gigi', 'softlens', 'minyak kayu putih',
      'tolak angin', 'paracetamol', 'panadol', 'plester', 'jamu', 'suplemen',
      'psikolog', 'terapi', 'optik', 'yoga', 'pilates',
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
      'bimbel', 'uang sekolah', 'uang kuliah', 'semesteran', 'wisuda',
      'skripsi', 'sertifikasi', 'toefl', 'ielts', 'bootcamp', 'workshop',
      'pelatihan', 'training', 'seragam', 'pensil', 'pulpen', 'bolpen',
      'photocopy', 'foto copy', 'fotocopy', 'ngeprint', 'jilid', 'ujian',
      'daftar ulang', 'paud', 'pesantren', 'ngaji',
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
      'mamah', 'emak', 'bunda', 'abah', 'nenek', 'kakek', 'mertua', 'ponakan',
      'keponakan', 'sepupu', 'susu anak', 'susu bayi', 'uang bulanan',
      'nafkah', 'pembantu', 'pengasuh', 'qurban', 'kurban', 'aqiqah', 'akikah',
      'takziah', 'pengamen', 'pengemis', 'angpao', 'angpau', 'santunan',
      'wakaf', 'perpuluhan', 'kolekte', 'jajan anak', 'uang jajan anak',
      'pacar',
    ],
  };

  static const incomeKeywords = <String, List<String>>{
    'gaji': ['gaji', 'gajian', 'salary', 'thr', 'upah',
      'lembur', 'uang lembur', 'tunjangan', 'payroll', 'gaji pokok',
    ],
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
      'honorarium', 'bayaran', 'bayaran proyek',
    ],
    'bonus': ['bonus', 'insentif', 'komisi', 'reward',
      'tip', 'tips', 'hadiah lomba',
    ],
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
      'kupon', 'deposito', 'bagi hasil', 'capital gain',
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
      'warisan', 'hasil jual', 'kiriman', 'transferan', 'sisa uang',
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
    'kasihin': 'keluarga',
    'ngasihin': 'keluarga',
    'sedekahin': 'keluarga',
    'jajanin': 'keluarga',
    'byr': '',
    'membayar': '',
    'bayarkan': '',
    'membeli': '',
    'belikan': '',
    'pesan': '',
    'pesen': '',
    'order': '',
    'checkout': '',
    'kena': '',
    'dipotong': '',
    'kepotong': '',
    'hilang': '',
    'transferin ke': '',
    'trf ke': '',
    'ngirim ke': '',
    'ngeluarin': '',
    'keluarin': '',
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
    'dapetin',
    'menerima',
    'dikirimin',
    'dikirimi',
    'ditransferin',
    'ditf',
    'dikasihin',
    'menang',
    'terjual',
    'kejual',
    'laku',
    'diganti',
    'reimburse',
    'nemu',
    'pencairan',
    'uang masuk',
    'duit masuk',
    'dana masuk',
    'gaji masuk',
  ];

  /// Orang yang wajar mengirim uang: "ibu transfer 200 ribu" = uang masuk.
  static const people = <String>[
    'ibu', 'mama', 'mamah', 'mami', 'emak', 'bunda', 'bapak', 'papa', 'papah',
    'ayah', 'abah', 'kakak', 'adik', 'adek', 'abang', 'om', 'tante', 'paman',
    'bibi', 'nenek', 'kakek', 'istri', 'suami', 'anak', 'pacar', 'mertua',
    'ponakan', 'keponakan', 'sepupu', 'ortu', 'teman', 'temen', 'kawan',
    'sahabat', 'saudara', 'bos', 'atasan', 'kantor', 'klien', 'client',
    'pelanggan', 'pembeli', 'customer', 'tetangga', 'orang',
  ];

  /// Kata yang pasti bukan nama pengirim.
  static const notNames = <String>[
    'aku', 'saya', 'gue', 'gw', 'gua', 'kami', 'kita', 'mau', 'buat', 'untuk',
    'beli', 'bayar', 'uang', 'duit', 'dana', 'total', 'biaya', 'habis', 'lupa',
    'lagi', 'juga', 'ini', 'itu', 'yang', 'di', 'ke', 'dari', 'pakai', 'minta',
    'tolong', 'catat', 'hari', 'sama', 'dengan', 'terima', 'dapat', 'masuk',
    'keluar', 'pulang', 'pergi', 'online', 'bank', 'atm', 'rekening', 'saldo',
    'pindah', 'sudah', 'udah', 'abis', 'baru', 'barusan', 'tadi',
  ];

  static final _sender = RegExp(
    r'^(?:(?:tadi|barusan|si|ada|alhamdulillah|eh|dan|terus|yang|pak|bu|mas|mbak|bang|kak)\s+)*((?:[a-z]+\s+){1,3}?)(?:(?:baru|barusan|udah|sudah|habis|abis|tadi)\s+)*(transfer|tf|trf|nransfer|ngetransfer|transferin|kirim|ngirim|kirimin|ngirimin|kasih|ngasih|kasi|ngasi|beri|memberi|bayar)\b(.*)$',
  );
  static final _toOther =
      RegExp(r'\b(?:ke|kepada)\s+(?!(?:aku|saya|gue|gw|rekening|sini)\b)[a-z]');
  static final _moneyFrom = RegExp(
    r'\b(?:uang|duit|kiriman|transferan|titipan|jatah|angpao|angpau|hadiah|kado|sangu)\b.*\bdari\s+[a-z]',
  );
  static final _comesIn = RegExp(r'\bmasuk(?:\s*$|\s+(?:rp|\d))');

  /// "ibu transfer 200 ribu", "uang jajan dari ibu": uangnya datang ke kita.
  static bool _isIncoming(String lower, {required bool paying, required bool thing}) {
    final m = _sender.firstMatch(lower);
    if (m != null) {
      final who = m[1]!.trim().split(' ');
      final known = people.contains(who.first);
      final rest = m[3]!;
      final next = RegExp(r'[a-z]+').firstMatch(rest)?.group(0) ?? '';
      final name = known ||
          who.every((w) => w.length > 2 && !notNames.contains(w) && !isKeyword(w));
      if (name && !_toOther.hasMatch(rest) && !people.contains(next)) {
        if (m[2] != 'bayar') return true;
        if (known && _match(rest, expenseKeywords) == null) return true;
      }
    }
    if (paying) return false;
    if (_moneyFrom.hasMatch(lower)) return true;
    return !thing && _comesIn.hasMatch(lower);
  }

  /// Ada kata kamus di [text]?
  static bool hasKeyword(String text) =>
      _match(text, expenseKeywords) != null ||
      _match(text, incomeKeywords) != null;

  static bool isKeyword(String w) =>
      expenseKeywords.values.any((l) => l.contains(w)) ||
      incomeKeywords.values.any((l) => l.contains(w));

  /// Bentuk lain dan salah dengar: "bensinnya", "parkiran", "bengsin".
  static ({String key, int pos})? _loose(
      String lower, Map<String, List<String>> dict) {
    for (final m in RegExp(r'[a-z]{5,}').allMatches(lower)) {
      final w = m.group(0)!;
      if (people.contains(w) || notNames.contains(w)) continue;
      final forms = [
        for (final end in const ['nya', 'kan', 'an', 'in', 'ku'])
          if (w.endsWith(end) && w.length - end.length >= 3)
            w.substring(0, w.length - end.length),
      ];
      for (final e in dict.entries) {
        if (forms.any(e.value.contains)) return (key: e.key, pos: m.start);
      }
      if (w.length < 6) continue;
      for (final e in dict.entries) {
        for (final kw in e.value) {
          if (kw.length >= 5 && kw[0] == w[0] && oneTypo(kw, w)) {
            return (key: e.key, pos: m.start);
          }
        }
      }
    }
    return null;
  }

  /// Beda paling banyak satu huruf (ganti, tambah, atau hilang).
  static bool oneTypo(String a, String b) {
    if ((a.length - b.length).abs() > 1) return false;
    var i = 0;
    while (i < a.length && i < b.length && a[i] == b[i]) {
      i++;
    }
    final x = a.substring(i), y = b.substring(i);
    if (x.isEmpty || y.isEmpty) return true;
    return x.substring(1) == y.substring(1) ||
        x.substring(1) == y ||
        x == y.substring(1);
  }

  static const _shares = {
    'berdua': 2, 'bertiga': 3, 'berempat': 4, 'berlima': 5, 'berenam': 6,
  };

  /// "2 x 15 ribu", "3 kopi masing-masing 20 ribu", "150 ribu dibagi 3".
  static int _scaled(int amount, String before, String after) {
    final all = '$before $after';
    final div = RegExp(r'\b(?:dibagi|di bagi|bagi|patungan)\s+(\d{1,2}|berdua|bertiga|berempat|berlima|berenam)\b(?!\s*(?:ribu|rb|juta|jt))')
        .firstMatch(all);
    if (div != null) {
      final n = _shares[div[1]] ?? int.tryParse(div[1]!) ?? 1;
      return n >= 2 ? (amount / n).round() : amount;
    }
    final mul = RegExp(r'(?:^|\s)(\d{1,2})\s*(?:x|kali|@)\s*$').firstMatch(before) ??
        RegExp(r'^\s*(?:x|kali)\s*(\d{1,2})\b').firstMatch(after) ??
        (RegExp(r'\b(?:masing[- ]masing|satunya|satuannya|per (?:orang|porsi|bungkus|gelas|buah|biji))\b')
                .hasMatch(all)
            ? RegExp(r'(?:^|\s)(\d{1,2})(?=\s+[a-z])').firstMatch(all)
            : null);
    final n = int.tryParse(mul?[1] ?? '') ?? 1;
    return n >= 1 ? amount * n : amount;
  }

  static final _lead = RegExp(
    r'^(?:(?:eh+|em+|hm+|anu|oke|ok|halo|hai|nah|tolong|coba|catat(?:kan|in)?|catet(?:in)?|dan|terus|trus|jadi|ya|aku|saya|gue|gw|tadi|baru|habis|abis|sudah|udah|buat|untuk)\s+)+(?=\S)',
    caseSensitive: false,
  );
  static final _tail = RegExp(
    r'(?:\s+(?:dong|ya|deh|nih|sih|aja|pakai|pake|via|dari|lewat|ke|di|sebesar|seharga|senilai|harganya|totalnya))+$',
    caseSensitive: false,
  );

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
    DateTime? now,
  }) {
    var text = SpokenText.normalize(input.trim());

    // ---- Tanggal: "kemarin", "tanggal 5" ----
    final day = DateWords.find(text, now ?? DateTime.now());
    if (day != null) {
      text = '${text.substring(0, day.start)} ${text.substring(day.end)}'
          .replaceAll(RegExp(r'\s+'), ' ')
          .replaceFirst(RegExp(r'^\s*,\s*'), '')
          .trim();
    }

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
    if (amount != null) {
      amount = _scaled(
          amount, lower.substring(0, used!.start), lower.substring(used.end));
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
    var inc = _match(lower, incomeKeywords);
    var exp = _match(lower, expenseKeywords);
    // Koreksi user sebelumnya lebih dipercaya daripada tebakan.
    final own = LearnedWords.find(lower, known: inc != null || exp != null);
    if (own != null) {
      final hit = (key: own.category, pos: exp?.pos ?? inc?.pos ?? 0);
      if (own.type == TxType.expense) {
        exp = hit;
      } else {
        inc = hit;
      }
    }
    if (inc == null && exp == null) {
      exp = _loose(lower, expenseKeywords);
      if (exp == null) inc = _loose(lower, incomeKeywords);
    }
    final ev = _match(lower, {
      for (final e in expenseVerbs.keys) e: [e],
    });
    final iv = _match(lower, {'v': incomeVerbs});
    if (!typeDetected) {
      TxType? t;
      if (_isIncoming(lower, paying: ev != null, thing: exp != null)) {
        t = TxType.income;
      } else if (ev != null || iv != null) {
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
      if (own != null && own.fixType) t = own.type;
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
        .trim()
        .replaceFirst(_lead, '')
        .replaceFirst(_tail, '')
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
      date: day?.date,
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

  /// Tanggal ikut ke transaksi sesudahnya: "kemarin makan 20rb, kopi 15rb".
  static List<QuickParse> parseMany(
    String input, {
    TxType defaultType = TxType.expense,
    List<(String, String)> accounts = const [],
    DateTime? now,
  }) {
    DateTime? day;
    return [
      for (final p in pieces(input, accounts: accounts))
        () {
          final r = parse(p, defaultType: defaultType, accounts: accounts, now: now);
          day = r.date ?? day;
          return r.withDate(day);
        }(),
    ];
  }

  /// Potongan kalimat, masing-masing satu catatan.
  static List<String> pieces(
    String input, {
    List<(String, String)> accounts = const [],
  }) => [
        for (final p in SpokenText.split(SpokenText.normalize(input.trim()),
            (t) => parse(t, accounts: accounts).amount != null))
          ..._splitByAmounts(p, accounts),
      ];

  /// Semua rekening yang disebut, urut kemunculan. [out]: "dari/pakai X",
  /// [into]: "ke X".
  static List<({String id, int start, int end, bool out, bool into})> findAccounts(
      String text, List<(String, String)> accounts) {
    final res = <({String id, int start, int end, bool out, bool into})>[];
    var masked = text;
    for (var i = 0; i < 6; i++) {
      final f = findAccount(masked, accounts);
      if (f == null) break;
      final hit = masked.substring(f.start, f.end).toLowerCase();
      if (!res.any((r) => r.id == f.id)) {
        res.add((
          id: f.id,
          start: f.start,
          end: f.end,
          out: RegExp(r'^(?:dari|pakai|pake|via|lewat)\b').hasMatch(hit),
          into: RegExp(r'^ke\b').hasMatch(hit),
        ));
      }
      masked = masked.replaceRange(f.start, f.end, '|' * (f.end - f.start));
    }
    return res..sort((a, b) => a.start.compareTo(b.start));
  }

  /// Kata kerja memindah uang antar rekening sendiri.
  static final moveVerb = RegExp(
    r'\b(?:transfer|tf|trf|nransfer|pindah(?:in|kan)?|mindah(?:in|kan)|geser|kirim|top ?up|isi|setor|nyetor|tarik|narik|masukin|simpan)\b',
    caseSensitive: false,
  );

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
      // Pindah saldo menyebut dua rekening: "transfer 100rb BCA ke GoPay".
      final move = moveVerb.hasMatch(text.substring(segStart, cut));
      for (var k = hasAcc ? 1 : 0; k < (move ? 2 : 1); k++) {
        final rest = text.substring(cut, amts[i + 1].start);
        final acc = findAccounts(rest, accounts).firstOrNull;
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

  /// Sebutan nominal sehari-hari.
  static const slang = <(String, String)>[
    (r'\bgo\s?ceng\b', '5 ribu'),
    (r'\bse\s?ceng\b', '1 ribu'),
    (r'\bnoceng\b', '2 ribu'),
    (r'\bce\s?ban\b', '10 ribu'),
    (r'\bnoban\b', '20 ribu'),
    (r'\bgo\s?ban\b', '50 ribu'),
    (r'\bjigo(?:\s+(?:ribu|rb))?\b', '25 ribu'),
    (r'\bgo\s?cap(?:\s+(?:ribu|rb))?\b', '50 ribu'),
    (r'\bpek\s?go(?:\s+(?:ribu|rb))?\b', '150 ribu'),
    (r'\bgo\s?pek\b', '500'),
    (r'\bce\s?pek\b', '100'),
    (r'\b(?:rebu(?:an)?|ribuan)\b', 'ribu'),
    (r'\b(?:jutaan|jeti|jete)\b', 'juta'),
    (r'\bsejeti\b', 'sejuta'),
    (r'(?<=\d)(?:\s*-?\s*an)(?=\s+(?:ribu|rb|juta|jt)\b)', ''),
    (r'(?<=\d)(\s*)(rb|jt|k)an\b', r' $2'),
    (r'(?<=\d)\s*perak\b', ''),
    (r'\bseperempat\s+juta\b', '250 ribu'),
  ];
  static final _slang = [
    for (final (a, b) in slang) (RegExp(a, caseSensitive: false), b),
  ];

  static const _amt = r'(?:rp\.?\s*)?\d[\d.,]*\s*(?:ribu|rb|k|juta|jt)?';
  static final _fixAmount = RegExp(
    '$_amt((?:\\s*,?\\s*\\b(?:eh+|salah|ralat|koreksi|maksudnya|maksudku|maksud saya|maksud aku|sori|sorry|maaf|bukan|tapi|deh|ding|duh)\\b)+)\\s*,?\\s*(?=(?:rp\\.?\\s*)?\\d)',
    caseSensitive: false,
  );
  static final _notButAmount = RegExp(
    '\\bbukan\\s+$_amt\\s*,?\\s*(?:tapi|melainkan)\\s+(?=(?:rp\\.?\\s*)?\\d)',
    caseSensitive: false,
  );
  static final _strongFix =
      RegExp(r'\b(?:eh+|salah|ralat|koreksi|maksud\w*)\b', caseSensitive: false);
  static final _fixWord = RegExp(
    r'\b(?!(?:ribu|rb|juta|jt)\b)[a-z]{3,}\s*,?\s+(?:(?:eh+|ralat)\s*,?\s+(?:bukan|salah|maksudnya|maksud saya)|ralat|maksudnya)\s*,?\s+(?=[a-z]{2,})',
    caseSensitive: false,
  );

  /// Ralat di tengah ucapan: "20 ribu eh bukan 25 ribu" -> "25 ribu",
  /// "kopi eh salah teh" -> "teh".
  static String _corrected(String t) => t
      .replaceAll(_notButAmount, '')
      .replaceAllMapped(
          _fixAmount, (m) => _strongFix.hasMatch(m[1]!) ? '' : m[0]!)
      .replaceAll(_fixWord, '');

  static String normalize(String raw) {
    if (raw.isEmpty) return raw;
    var input = raw;
    for (final (re, to) in _slang) {
      input = input.replaceAllMapped(
          re, (m) => to.contains(r'$2') ? ' ${m[2]}' : to);
    }
    final toks = RegExp(r'\S+').allMatches(input).toList();
    final out = StringBuffer();
    var last = 0;
    var i = 0;
    while (i < toks.length) {
      // runtun token angka berurutan
      var j = i;
      while (j < toks.length && _isNumTok(toks, j)) {
        // "dua | dua puluh ribu", "tanggal lima | dua puluh ribu"
        if (j > i && _startsNew(toks[j - 1].group(0)!, toks[j].group(0)!)) break;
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
        // "1 juta 200" = 1.200.000
        final tail = run.length == 3 &&
            run[1] == 'juta' &&
            RegExp(r'^[1-9]\d\d$').hasMatch(run[2]);
        final v = (hasWord || bigCount >= 2 || tail) ? _value(run) : null;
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
    return _corrected(out
        .toString()
        .replaceAll(RegExp(r'\s*\brupiah\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim());
  }

  /// Dua angka satuan berurutan berarti dua bilangan berbeda.
  static bool _startsNew(String prev, String cur) {
    bool unit(String t) =>
        _digits.containsKey(t.toLowerCase()) || _numTok.hasMatch(t);
    return unit(prev) && unit(cur);
  }

  static bool _isNumTok(List<RegExpMatch> toks, int j) {
    final t = toks[j].group(0)!.toLowerCase();
    if (t == 'setengah') {
      // hanya angka bila diikuti ribu/juta/miliar ("setengah juta")
      // atau mengikutinya ("dua juta setengah")
      bool big(int k) {
        if (k < 0 || k >= toks.length) return false;
        final w = toks[k].group(0)!.toLowerCase();
        return _big.containsKey(w) || w == 'sejuta' || w == 'seribu';
      }

      return big(j + 1) || big(j - 1);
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
    double total = 0, group = 0, small = 0, unit = 0;
    for (final (i, t) in run.indexed) {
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
        final next = i + 1 < run.length ? run[i + 1] : '';
        if (_big.containsKey(next)) {
          small += 0.5;
        } else {
          total += unit / 2;
        }
      } else if (t == 'seribu') {
        total += unit = 1000;
      } else if (t == 'sejuta') {
        total += unit = 1000000;
      } else if (_big.containsKey(t)) {
        final g = group + small;
        unit = _big[t]!.toDouble();
        total += (g == 0 ? 1 : g) * unit;
        group = 0;
        small = 0;
      }
    }
    var rest = group + small;
    // "sejuta dua ratus" = 1.200.000, "dua juta lima" = 2.500.000
    if (unit == 1000000) {
      if (rest >= 100 && rest < 1000) rest *= 1000;
      if (rest >= 1 && rest < 10) rest *= 100000;
    }
    final v = (total + rest).round();
    return v > 0 ? v : null;
  }

  static final _sep = RegExp(
    r'\s*(?:,(?!\d)|;|\b(?:dan|terus|trus|(?<!(?:hari|minggu|pekan|bulan|tahun|yang|yg|senin|selasa|rabu|kamis|jumat|sabtu) )lalu|sama|kemudian|habis itu|abis itu|plus|serta)\b)\s*',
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
