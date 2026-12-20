import '../core/icons.dart';
import 'package:material_ui/material_ui.dart' show Color, IconData;

import '../core/theme.dart';

enum TxType { expense, income }

class Category {
  final String key;
  final String name;
  final Color color;
  final TxType type;
  const Category(this.key, this.name, this.color, this.type);

  IconData get icon => AppIcons.of(key);
}

const expenseCategories = [
  Category('makan', 'Makan', C.peach, TxType.expense),
  Category('kopi', 'Kopi & Jajan', Color(0xFFD9A47A), TxType.expense),
  Category('transport', 'Transport', C.sky, TxType.expense),
  Category('belanja', 'Belanja', C.pink, TxType.expense),
  Category('tagihan', 'Tagihan', C.lavender, TxType.expense),
  Category('hiburan', 'Hiburan', C.coral, TxType.expense),
  Category('kesehatan', 'Kesehatan', C.mint, TxType.expense),
  Category('pendidikan', 'Pendidikan', Color(0xFF9EE6FF), TxType.expense),
  Category('keluarga', 'Keluarga', Color(0xFFFFE07A), TxType.expense),
  Category('lainnya', 'Lainnya', C.muted, TxType.expense),
];

const incomeCategories = [
  Category('gaji', 'Gaji', C.lime, TxType.income),
  Category('freelance', 'Freelance', C.mint, TxType.income),
  Category('bonus', 'Bonus', C.peach, TxType.income),
  Category('investasi', 'Hasil Investasi', C.sky, TxType.income),
  Category('masuk_lain', 'Lainnya', C.lavender, TxType.income),
];

bool isValidCategory(String key, TxType type) =>
    (type == TxType.expense ? expenseCategories : incomeCategories)
        .any((c) => c.key == key);

Category categoryOf(String key) => [...expenseCategories, ...incomeCategories]
    .firstWhere((c) => c.key == key, orElse: () => expenseCategories.last);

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
  }) =>
      Txn(
        id: id,
        type: type ?? this.type,
        amount: amount ?? this.amount,
        category: category ?? this.category,
        note: note ?? this.note,
        occurredAt: occurredAt ?? this.occurredAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
        synced: synced ?? this.synced,
        accountId: identical(accountId, _keep) ? this.accountId : accountId as String?,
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
        occurredAt:
            DateTime.fromMillisecondsSinceEpoch(m['occurred_at'] as int),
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
class Account {
  final String id;
  final String name;
  /// Kunci ikon (lihat AppIcons). Kolom server tetap bernama 'emoji'.
  final String icon;
  final int opening;
  final int sort;
  final DateTime updatedAt;
  final bool deleted;
  final bool synced;

  const Account({
    required this.id,
    required this.name,
    this.icon = 'bank',
    this.opening = 0,
    this.sort = 0,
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
    DateTime? updatedAt,
    bool? deleted,
    bool? synced,
  }) =>
      Account(
        id: id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        opening: opening ?? this.opening,
        sort: sort ?? this.sort,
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
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };

  factory Account.fromRemote(Map<String, dynamic> m) => Account(
        id: m['id'] as String,
        name: m['name'] as String,
        icon: AppIcons.account(m['emoji'] as String?),
        opening: (m['opening'] as num).toInt(),
        sort: (m['sort'] as num?)?.toInt() ?? 0,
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
