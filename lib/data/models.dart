import 'dart:convert';

import '../core/icons.dart';

import 'package:material_ui/material_ui.dart' show Color, IconData;

import '../core/theme.dart';
import 'categories.dart';

enum TxType { expense, income }

class Category {
  final String key;
  final String name;
  final Hue hue;
  final TxType type;

  /// Khusus kategori buatan user.
  final String? iconKey;
  final bool hidden; // sudah dihapus, tetapi masih dipakai transaksi lama
  const Category(this.key, this.name, this.hue, this.type,
      {this.iconKey, this.hidden = false});

  Category copyWith({String? name, String? iconKey, bool? hidden}) =>
      Category(key, name ?? this.name, hue, type,
          iconKey: iconKey ?? this.iconKey, hidden: hidden ?? this.hidden);

  IconData get icon => AppIcons.of(iconKey ?? key);
  Color get color => hue.color;
}

const expenseCategories = [
  Category('makan', 'Makan', Hue.peach, TxType.expense),
  Category('kopi', 'Kopi & Jajan', Hue.brown, TxType.expense),
  Category('transport', 'Transport', Hue.sky, TxType.expense),
  Category('belanja', 'Belanja', Hue.pink, TxType.expense),
  Category('tagihan', 'Tagihan', Hue.lavender, TxType.expense),
  Category('hiburan', 'Hiburan', Hue.coral, TxType.expense),
  Category('kesehatan', 'Kesehatan', Hue.mint, TxType.expense),
  Category('pendidikan', 'Pendidikan', Hue.cyan, TxType.expense),
  Category('keluarga', 'Keluarga', Hue.yellow, TxType.expense),
  Category('lainnya', 'Lainnya', Hue.muted, TxType.expense),
];

const incomeCategories = [
  Category('gaji', 'Gaji', Hue.accent, TxType.income),
  Category('freelance', 'Freelance', Hue.mint, TxType.income),
  Category('bonus', 'Bonus', Hue.peach, TxType.income),
  Category('investasi', 'Hasil Investasi', Hue.sky, TxType.income),
  Category('masuk_lain', 'Lainnya', Hue.lavender, TxType.income),
];

/// Dicatat oleh fitur Utang & piutang; tidak ditawarkan di form transaksi.
const debtCategories = [
  Category('meminjamkan', 'Meminjamkan', Hue.coral, TxType.expense),
  Category('terima_pinjaman', 'Dapat pinjaman', Hue.mint, TxType.income),
  Category('bayar_utang', 'Bayar utang', Hue.coral, TxType.expense),
  Category('piutang_kembali', 'Piutang kembali', Hue.mint, TxType.income),
];

bool isValidCategory(String key, TxType type) =>
    Categories.of(type).any((c) => c.key == key);

Category categoryOf(String key) => [
  ...expenseCategories,
  ...incomeCategories,
  ...debtCategories,
  ...Categories.custom,
].firstWhere(
  (c) => c.key == key,
  orElse: () =>
      Categories.isCustom(key) ? Categories.fromKey(key) : expenseCategories.last,
);

class Txn {
  final String id;
  final TxType type;
  final int amount; // rupiah, selalu positif
  final String category;
  final String note;
  final DateTime occurredAt;
  final DateTime updatedAt;
  final bool deleted;
  final bool synced;

  /// Rekening sumber/tujuan (null = tidak terikat rekening).
  final String? accountId;

  const Txn({
    required this.id,
    required this.type,
    required this.amount,
    required this.category,
    this.note = '',
    required this.occurredAt,
    required this.updatedAt,
    this.deleted = false,
    this.synced = false,
    this.accountId,
  });

  bool get isExpense => type == TxType.expense;

  /// Pinjam-meminjam dan pembayarannya: mengubah saldo rekening, tetapi
  /// bukan pemasukan atau pengeluaran.
  bool get isLoan => debtCategories.any((c) => c.key == category);

  /// Pengeluaran sungguhan (tanpa utang piutang).
  bool get isSpending => isExpense && !isLoan;
  Category get cat => categoryOf(category);

  Txn copyWith({
    TxType? type,
    int? amount,
    String? category,
    String? note,
    DateTime? occurredAt,
    DateTime? updatedAt,
    bool? deleted,
    bool? synced,
    Object? accountId = _keep,
  }) => Txn(
    id: id,
    type: type ?? this.type,
    amount: amount ?? this.amount,
    category: category ?? this.category,
    note: note ?? this.note,
    occurredAt: occurredAt ?? this.occurredAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
    synced: synced ?? this.synced,
    accountId: identical(accountId, _keep)
        ? this.accountId
        : accountId as String?,
  );

  Map<String, Object?> toDb() => {
    'id': id,
    'type': type.name,
    'amount': amount,
    'category': category,
    'note': note,
    'occurred_at': occurredAt.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
    'deleted': deleted ? 1 : 0,
    'synced': synced ? 1 : 0,
    'account_id': accountId,
  };

  factory Txn.fromDb(Map<String, Object?> m) => Txn(
    id: m['id'] as String,
    type: TxType.values.byName(m['type'] as String),
    amount: m['amount'] as int,
    category: m['category'] as String,
    note: (m['note'] as String?) ?? '',
    occurredAt: DateTime.fromMillisecondsSinceEpoch(m['occurred_at'] as int),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(m['updated_at'] as int),
    deleted: (m['deleted'] as int) == 1,
    synced: (m['synced'] as int) == 1,
    accountId: m['account_id'] as String?,
  );

  /// Format baris di tabel Supabase `transactions`.
  Map<String, Object?> toRemote() => {
    'id': id,
    'type': type.name,
    'amount': amount,
    'category': category,
    'note': note,
    'occurred_at': occurredAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'deleted': deleted,
    'account_id': accountId,
  };

  factory Txn.fromRemote(Map<String, dynamic> m) => Txn(
    id: m['id'] as String,
    type: TxType.values.byName(m['type'] as String),
    amount: (m['amount'] as num).toInt(),
    category: m['category'] as String,
    note: (m['note'] as String?) ?? '',
    occurredAt: DateTime.parse(m['occurred_at'] as String).toLocal(),
    updatedAt: DateTime.parse(m['updated_at'] as String).toLocal(),
    deleted: m['deleted'] as bool? ?? false,
    synced: true,
    accountId: m['account_id'] as String?,
  );
}

const _keep = Object();

/// Rekening / dompet: BCA, Mandiri, GoPay, tunai, dll.
///
/// Saldo = [opening] + pemasukan - pengeluaran yang memakai rekening ini.
/// "Cocokkan saldo" dan "pindah saldo" menggeser [opening], jadi tidak
/// mengotori statistik pemasukan/pengeluaran.
/// Biaya admin & bunga bulanan sebuah rekening, dicatat otomatis.
class AccountAuto {
  /// Biaya admin per bulan (Rp). 0 = tidak ada.
  final int fee;

  /// Tanggal potong admin: 0 = akhir bulan, 1..31 = tanggal tertentu.
  final int feeDay;

  /// Admin gratis bila saldo akhir bulan sebelumnya minimal segini (0 = tidak ada).
  final int waive;

  /// Bunga per tahun (basis poin, 250 = 2,5%) bila tidak bertingkat.
  final int rateBp;

  /// Bunga bertingkat menurut saldo: (saldo minimum, basis poin), urut naik.
  /// Kosong = pakai [rateBp] untuk semua saldo.
  final List<(int, int)> tiers;

  /// true = progresif (tiap bagian saldo dapat bunga tingkatnya sendiri,
  /// mis. Jenius); false = seluruh saldo pakai satu tingkat.
  final bool progressive;

  /// Tanggal bunga masuk: 0 = akhir bulan.
  final int rateDay;

  /// Potong pajak bunga 20% bila saldo di bank yang sama > Rp 7,5 juta.
  final bool tax;

  /// Nama bank, untuk menggabungkan saldo semua kantong di bank yang sama
  /// saat menentukan batas pajak. Kosong = rekening ini saja.
  final String bank;

  /// Deposito: bunga dibayar tiap [every] bulan (tenor) dan menambah pokok
  /// (perpanjangan otomatis). Tabungan: [every] = 1.
  final bool deposit;
  final int every;

  /// Berlaku sejak (yyyy-mm-dd). Bulan sebelumnya tidak dicatat.
  final String start;

  const AccountAuto({
    this.fee = 0,
    this.feeDay = 0,
    this.waive = 0,
    this.rateBp = 0,
    this.tiers = const [],
    this.progressive = false,
    this.rateDay = 0,
    this.tax = true,
    this.bank = '',
    this.deposit = false,
    this.every = 1,
    this.start = '',
  });

  static const none = AccountAuto();
  static const maxFee = 1000000;
  static const maxRateBp = 2000; // 20% p.a.
  static const maxTiers = 8;
  static const taxThreshold = 7500000;
  static const taxRate = 0.2;

  bool get hasRate => rateBp > 0 || tiers.any((t) => t.$2 > 0);
  bool get active => fee > 0 || hasRate;

  /// Bunga (basis poin) untuk saldo [balance].
  int rateFor(int balance) {
    if (tiers.isEmpty) return rateBp;
    var r = 0;
    for (final (min, bp) in tiers) {
      if (balance >= min) r = bp;
    }
    return r;
  }

  /// Bunga setahun (Rp, kotor) untuk saldo [balance].
  double yearlyInterest(int balance) {
    if (balance <= 0) return 0;
    if (!progressive || tiers.isEmpty) {
      return balance * rateFor(balance) / 10000;
    }
    var total = 0.0;
    for (var i = 0; i < tiers.length; i++) {
      final (min, bp) = tiers[i];
      if (balance <= min) break;
      final upper = i + 1 < tiers.length ? tiers[i + 1].$1 : balance;
      final slice = (balance < upper ? balance : upper) - min;
      total += slice * bp / 10000;
    }
    return total;
  }

  /// Sama secara jadwal (tanpa melihat [start]).
  bool sameRules(AccountAuto o) =>
      fee == o.fee &&
      feeDay == o.feeDay &&
      waive == o.waive &&
      rateBp == o.rateBp &&
      _sameTiers(tiers, o.tiers) &&
      progressive == o.progressive &&
      rateDay == o.rateDay &&
      tax == o.tax &&
      bank == o.bank &&
      deposit == o.deposit &&
      every == o.every;

  static bool _sameTiers(List<(int, int)> a, List<(int, int)> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  AccountAuto copyWith({
    int? fee,
    int? feeDay,
    int? waive,
    int? rateBp,
    List<(int, int)>? tiers,
    bool? progressive,
    int? rateDay,
    bool? tax,
    String? bank,
    bool? deposit,
    int? every,
    String? start,
  }) => AccountAuto(
    fee: fee ?? this.fee,
    feeDay: feeDay ?? this.feeDay,
    waive: waive ?? this.waive,
    rateBp: rateBp ?? this.rateBp,
    tiers: tiers ?? this.tiers,
    progressive: progressive ?? this.progressive,
    rateDay: rateDay ?? this.rateDay,
    tax: tax ?? this.tax,
    bank: bank ?? this.bank,
    deposit: deposit ?? this.deposit,
    every: every ?? this.every,
    start: start ?? this.start,
  );

  Map<String, Object?> toJson() => active
      ? {
          'f': fee,
          'fd': feeDay,
          if (waive > 0) 'w': waive,
          'r': rateBp,
          if (tiers.isNotEmpty)
            'tr': [
              for (final (m, b) in tiers) [m, b],
            ],
          'rd': rateDay,
          't': tax,
          if (bank.isNotEmpty) 'b': bank,
          if (progressive) 'pg': true,
          if (deposit) 'dp': true,
          if (every != 1) 'e': every,
          's': start,
        }
      : const {};

  /// Data dari server/HP lain divalidasi ketat.
  factory AccountAuto.fromJson(Object? raw) {
    Map? m;
    if (raw is String && raw.isNotEmpty) {
      try {
        m = jsonDecode(raw) as Map?;
      } catch (_) {}
    } else if (raw is Map) {
      m = raw;
    }
    if (m == null) return none;
    int i(Object? v, int max) => v is num ? v.toInt().clamp(0, max) : 0;
    final s = m['s'];
    final b = m['b'];
    return AccountAuto(
      fee: i(m['f'], maxFee),
      feeDay: i(m['fd'], 31),
      waive: i(m['w'], 1000000000000),
      rateBp: i(m['r'], maxRateBp),
      tiers: parseTiers(m['tr']),
      rateDay: i(m['rd'], 31),
      tax: m['t'] is bool ? m['t'] as bool : true,
      bank: b is String ? (b.length > 24 ? b.substring(0, 24) : b) : '',
      deposit: m['dp'] == true,
      progressive: m['pg'] == true,
      every: i(m['e'], 12) == 0 ? 1 : i(m['e'], 12),
      start: s is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s) ? s : '',
    );
  }

  /// [[saldo_min, bp], ...] -> urut naik; data rusak diabaikan.
  static List<(int, int)> parseTiers(Object? raw) {
    if (raw is! List) return const [];
    final out = <(int, int)>[];
    for (final t in raw.take(maxTiers)) {
      if (t is List && t.length == 2 && t[0] is num && t[1] is num) {
        final min = (t[0] as num).toInt();
        final bp = (t[1] as num).toInt();
        if (min < 0 || min > 1000000000000 || bp < 0 || bp > maxRateBp) {
          continue;
        }
        out.add((min, bp));
      }
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return out;
  }
}

class Account {
  final String id;
  final String name;

  /// Kunci ikon (lihat AppIcons). Kolom server tetap bernama 'emoji'.
  final String icon;
  final int opening;
  final int sort;
  final AccountAuto auto;
  final DateTime updatedAt;
  final bool deleted;
  final bool synced;

  const Account({
    required this.id,
    required this.name,
    this.icon = 'bank',
    this.opening = 0,
    this.sort = 0,
    this.auto = AccountAuto.none,
    required this.updatedAt,
    this.deleted = false,
    this.synced = false,
  });

  static const maxName = 24;
  static const maxAbs = 1000000000000;

  Account copyWith({
    String? name,
    String? icon,
    int? opening,
    int? sort,
    AccountAuto? auto,
    DateTime? updatedAt,
    bool? deleted,
    bool? synced,
  }) => Account(
    id: id,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    opening: opening ?? this.opening,
    sort: sort ?? this.sort,
    auto: auto ?? this.auto,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
    synced: synced ?? this.synced,
  );

  Map<String, Object?> toDb() => {
    'id': id,
    'name': name,
    'emoji': icon,
    'opening': opening,
    'sort': sort,
    'auto': auto.active ? jsonEncode(auto.toJson()) : '',
    'updated_at': updatedAt.millisecondsSinceEpoch,
    'deleted': deleted ? 1 : 0,
    'synced': synced ? 1 : 0,
  };

  factory Account.fromDb(Map<String, Object?> m) => Account(
    id: m['id'] as String,
    name: m['name'] as String,
    icon: AppIcons.account(m['emoji'] as String?),
    opening: m['opening'] as int,
    sort: (m['sort'] as int?) ?? 0,
    auto: AccountAuto.fromJson(m['auto']),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(m['updated_at'] as int),
    deleted: (m['deleted'] as int) == 1,
    synced: (m['synced'] as int) == 1,
  );

  Map<String, Object?> toRemote() => {
    'id': id,
    'name': name,
    'emoji': icon,
    'opening': opening,
    'sort': sort,
    'auto': auto.toJson(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'deleted': deleted,
  };

  factory Account.fromRemote(Map<String, dynamic> m) => Account(
    id: m['id'] as String,
    name: m['name'] as String,
    icon: AppIcons.account(m['emoji'] as String?),
    opening: (m['opening'] as num).toInt(),
    sort: (m['sort'] as num?)?.toInt() ?? 0,
    auto: AccountAuto.fromJson(m['auto']),
    updatedAt: DateTime.parse(m['updated_at'] as String).toLocal(),
    deleted: m['deleted'] as bool? ?? false,
    synced: true,
  );
}

/// Saldo per rekening = opening + pemasukan - pengeluaran rekening itu.
Map<String, int> computeBalances(List<Account> accs, List<Txn> txs) {
  final m = {for (final a in accs) a.id: a.opening};
  for (final t in txs) {
    final id = t.accountId;
    if (t.deleted || id == null || !m.containsKey(id)) continue;
    m[id] = m[id]! + (t.isExpense ? -t.amount : t.amount);
  }
  return m;
}

/// Pilihan ikon rekening.
