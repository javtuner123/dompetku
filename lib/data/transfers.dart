/// Satu kali pindah saldo antar rekening sendiri.
/// Hanya catatan: saldo kedua rekening diubah bersamaan saat disimpan.
class Transfer {
  final String id;
  final String fromId;
  final String toId;
  final int amount; // rupiah, selalu positif
  final String note;
  final DateTime at;
  final DateTime updatedAt;

  /// Sudah dibatalkan; saldo kedua rekening sudah dikembalikan.
  final bool deleted;
  final bool synced;

  const Transfer({
    required this.id,
    required this.fromId,
    required this.toId,
    required this.amount,
    this.note = '',
    required this.at,
    required this.updatedAt,
    this.deleted = false,
    this.synced = false,
  });

  static const maxNote = 200;

  Transfer copyWith({DateTime? updatedAt, bool? deleted, bool? synced}) =>
      Transfer(
        id: id,
        fromId: fromId,
        toId: toId,
        amount: amount,
        note: note,
        at: at,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
        synced: synced ?? this.synced,
      );

  Map<String, Object?> toDb() => {
    'id': id,
    'from_id': fromId,
    'to_id': toId,
    'amount': amount,
    'note': note,
    'occurred_at': at.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
    'deleted': deleted ? 1 : 0,
    'synced': synced ? 1 : 0,
  };

  factory Transfer.fromDb(Map<String, Object?> m) => Transfer(
    id: m['id'] as String,
    fromId: m['from_id'] as String,
    toId: m['to_id'] as String,
    amount: m['amount'] as int,
    note: (m['note'] as String?) ?? '',
    at: DateTime.fromMillisecondsSinceEpoch(m['occurred_at'] as int),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(m['updated_at'] as int),
    deleted: m['deleted'] == 1,
    synced: m['synced'] == 1,
  );

  Map<String, Object?> toRemote() => {
    'id': id,
    'from_id': fromId,
    'to_id': toId,
    'amount': amount,
    'note': note,
    'occurred_at': at.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'deleted': deleted,
  };

  factory Transfer.fromRemote(Map<String, dynamic> m) => Transfer(
    id: m['id'] as String,
    fromId: m['from_id'] as String,
    toId: m['to_id'] as String,
    amount: (m['amount'] as num).toInt(),
    note: (m['note'] as String?) ?? '',
    at: DateTime.parse(m['occurred_at'] as String).toLocal(),
    updatedAt: DateTime.parse(m['updated_at'] as String).toLocal(),
    deleted: m['deleted'] as bool,
    synced: true,
  );
}
