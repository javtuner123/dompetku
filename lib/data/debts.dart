import 'dart:math';

import 'package:uuid/uuid.dart';

import 'models.dart';

/// utang = saya berutang ke orang; piutang = orang berutang ke saya.
enum DebtKind { utang, piutang }

class Debt {
  /// Banyaknya catatan yang ikut disalin ke profil akun selama server belum
  /// punya tabel debts. Di HP sendiri tidak ada batasnya.
  static const profileMax = 60;
  static const maxPayments = 500;

  final String id;
  final String person;
  final DebtKind kind;
  final int amount;

  /// Pembayaran yang hanya ditandai, tanpa mengubah saldo rekening.
  final int manualPaid;

  /// Banyaknya pembayaran yang dicatat sebagai transaksi. Id transaksinya
  /// tetap ([paymentId]), jadi menghapus/mengubah transaksi itu otomatis
  /// mengembalikan/menyesuaikan sisa utang.
  final int payCount;

  /// Pembayaran lewat transaksi (diisi [attachDebtPayments], tidak disimpan).
  final List<Txn> payments;

  /// Uang yang keluar/masuk rekening saat utang ini terjadi (diisi
  /// [attachDebtPayments], tidak disimpan). null = saldo tidak diubah.
  final Txn? origin;
  final String note;
  final DateTime date;

  const Debt({
    required this.id,
    required this.person,
    required this.kind,
    required this.amount,
    this.manualPaid = 0,
    this.payCount = 0,
    this.payments = const [],
    this.origin,
    this.note = '',
    required this.date,
  });

  static String paymentId(String debtId, int n) =>
      const Uuid().v5(Namespace.url.value, 'dompetku:debt:$debtId:$n');

  static String originId(String debtId) =>
      const Uuid().v5(Namespace.url.value, 'dompetku:debt:$debtId:asal');

  int get paid =>
      min(amount, manualPaid + payments.fold(0, (a, t) => a + t.amount));
  int get remaining => max(0, amount - paid);
  bool get settled => remaining == 0;

  Debt copyWith({
    int? amount,
    int? manualPaid,
    int? payCount,
    List<Txn>? payments,
    Txn? origin,
    String? note,
  }) =>
      Debt(
        id: id,
        person: person,
        kind: kind,
        amount: amount ?? this.amount,
        manualPaid: manualPaid ?? this.manualPaid,
        payCount: payCount ?? this.payCount,
        payments: payments ?? this.payments,
        origin: origin ?? this.origin,
        note: note ?? this.note,
        date: date,
      );

  Map<String, Object> toJson() => {
        'id': id,
        'p': person,
        'k': kind.name,
        'a': amount,
        'pd': manualPaid,
        if (payCount > 0) 'pc': payCount,
        'n': note,
        'd': _ymd(date),
      };

  static Debt? fromJson(Object? o) {
    if (o is! Map) return null;
    final id = o['id'], p = o['p'], a = o['a'];
    if (id is! String || p is! String || a is! num || p.trim().isEmpty) return null;
    final amount = a.toInt().clamp(0, 1000000000000);
    if (amount <= 0) return null;
    return Debt(
      id: id,
      person: p.length > 40 ? p.substring(0, 40) : p,
      kind: o['k'] == 'piutang' ? DebtKind.piutang : DebtKind.utang,
      amount: amount,
      manualPaid: o['pd'] is num ? (o['pd'] as num).toInt().clamp(0, amount) : 0,
      payCount: o['pc'] is num ? (o['pc'] as num).toInt().clamp(0, maxPayments) : 0,
      note: o['n'] is String ? o['n'] as String : '',
      date: o['d'] is String ? DateTime.tryParse(o['d'] as String) ?? DateTime(2000) : DateTime(2000),
    );
  }

  static List<Debt> listFromJson(Object? o) => o is List
      ? o.map(fromJson).whereType<Debt>().take(profileMax).toList()
      : const [];

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, Object?> toDb(DateTime updatedAt) => {
        'id': id,
        'person': person,
        'kind': kind.name,
        'amount': amount,
        'manual_paid': manualPaid,
        'pay_count': payCount,
        'note': note,
        'date': _ymd(date),
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'deleted': 0,
        'synced': 0,
      };

  factory Debt.fromDb(Map<String, Object?> m) => Debt(
        id: m['id'] as String,
        person: m['person'] as String,
        kind: m['kind'] == 'piutang' ? DebtKind.piutang : DebtKind.utang,
        amount: m['amount'] as int,
        manualPaid: m['manual_paid'] as int,
        payCount: min(m['pay_count'] as int, maxPayments),
        note: m['note'] as String,
        date: DateTime.parse(m['date'] as String),
      );

  /// Baris database HP <-> baris server.
  static Map<String, Object?> rowToRemote(Map<String, Object?> m) => {
        ...m,
        'updated_at': DateTime.fromMillisecondsSinceEpoch(m['updated_at'] as int)
            .toUtc()
            .toIso8601String(),
        'deleted': m['deleted'] == 1,
      }..remove('synced');

  static Map<String, Object?> rowFromRemote(Map<String, dynamic> m) => {
        for (final k in const ['id', 'person', 'kind', 'note', 'date']) k: m[k] as String,
        for (final k in const ['amount', 'manual_paid', 'pay_count'])
          k: (m[k] as num).toInt(),
        'updated_at': DateTime.parse(m['updated_at'] as String).millisecondsSinceEpoch,
        'deleted': m['deleted'] == true ? 1 : 0,
        'synced': 1,
      };

  static String key(String person) => person.trim().toLowerCase();
}

/// Yang disalin ke profil akun: belum lunas dulu, lalu yang terbaru.
List<Debt> debtsForProfile(List<Debt> all) => ([...all]
      ..sort((a, b) => a.settled != b.settled
          ? (a.settled ? 1 : -1)
          : b.date.compareTo(a.date)))
    .take(Debt.profileMax)
    .toList();

/// Ringkasan per orang.
class DebtPerson {
  final String name;
  final DebtKind kind;
  final List<Debt> items;
  const DebtPerson(this.name, this.kind, this.items);
  int get remaining => items.fold(0, (a, d) => a + d.remaining);
  bool get settled => remaining == 0;
}

/// Rekap satu arah, termasuk yang sudah lunas.
typedef DebtTotals = ({int total, int paid, int remaining});

DebtTotals debtTotals(List<Debt> all, DebtKind kind) {
  final list = all.where((d) => d.kind == kind);
  return (
    total: list.fold(0, (a, d) => a + d.amount),
    paid: list.fold(0, (a, d) => a + d.paid),
    remaining: list.fold(0, (a, d) => a + d.remaining),
  );
}

List<DebtPerson> groupDebts(List<Debt> all, DebtKind kind) {
  final map = <String, List<Debt>>{};
  for (final d in all.where((d) => d.kind == kind)) {
    (map[Debt.key(d.person)] ??= []).add(d);
  }
  final out = [
    for (final l in map.values)
      DebtPerson(l.first.person, kind, l..sort((a, b) => a.date.compareTo(b.date))),
  ];
  out.sort((a, b) {
    if (a.settled != b.settled) return a.settled ? 1 : -1;
    return b.remaining.compareTo(a.remaining);
  });
  return out;
}

TxType _originType(DebtKind k) =>
    k == DebtKind.utang ? TxType.income : TxType.expense;

String _originNote(Debt d) =>
    '${d.kind == DebtKind.utang ? 'Pinjam dari' : 'Dipinjam'} ${d.person}'
    '${d.note.isEmpty ? '' : ': ${d.note}'}';

/// Yang sudah dibayar menurut catatannya; nominal utang tidak boleh di bawah ini.
int debtPaidRaw(Debt d) =>
    d.manualPaid + d.payments.fold(0, (a, t) => a + t.amount);

/// Betulkan nominal/keterangan. Transaksi asalnya ikut diubah supaya saldo
/// rekening menyesuaikan, dan label "Pelunasan" dibetulkan bila ternyata
/// belum lunas. null bila nominalnya tidak sah.
///
/// [moveAccount]: rekening asalnya juga diganti ke [accountId]; null berarti
/// tidak mengubah saldo, jadi transaksi asalnya dihapus.
({Debt debt, List<Txn> txns})? editDebt(Debt d, int amount, String note, DateTime now,
    {bool moveAccount = false, String? accountId}) {
  if (amount <= 0 || amount > 1000000000000 || amount < debtPaidRaw(d)) return null;
  final next = d.copyWith(amount: amount, note: note);
  final o = d.origin;
  final open = amount > debtPaidRaw(d);
  return (
    debt: next,
    txns: [
      if (o != null && moveAccount && accountId == null)
        o.copyWith(deleted: true, updatedAt: now, synced: false)
      else if (o == null && moveAccount && accountId != null)
        buildDebtOrigin(next, accountId, d.date)
      else if (o != null)
        o.copyWith(
          amount: amount,
          accountId: moveAccount ? accountId : o.accountId,
          // Keterangan transaksi yang sudah diubah sendiri dibiarkan.
          note: o.note == _originNote(d) ? _originNote(next) : o.note,
          updatedAt: now,
          synced: false,
        ),
      for (final t in d.payments)
        if (open && t.note.startsWith('Pelunasan utang'))
          t.copyWith(
            note: t.note.replaceFirst('Pelunasan', 'Cicilan'),
            updatedAt: now,
            synced: false,
          ),
    ],
  );
}

/// Transaksi saat utang terjadi: aku berutang = uang masuk ke rekening,
/// orang berutang = uang keluar dari rekening.
Txn buildDebtOrigin(Debt d, String accountId, DateTime at) {
  final mine = d.kind == DebtKind.utang;
  return Txn(
    id: Debt.originId(d.id),
    type: _originType(d.kind),
    amount: d.amount,
    category: mine ? 'terima_pinjaman' : 'meminjamkan',
    note: _originNote(d),
    occurredAt: at,
    updatedAt: DateTime.now(),
    accountId: accountId,
  );
}

/// Lengkapi tiap utang dengan transaksi asal dan pembayarannya (terbaru di
/// depan). Bila nominal transaksi asalnya diubah, utangnya ikut.
List<Debt> attachDebtPayments(List<Debt> all, List<Txn> txns) {
  if (all.isEmpty) return all;
  final byId = {for (final t in txns) t.id: t};
  return [
    for (final d in all)
      () {
        final o = byId[Debt.originId(d.id)];
        final origin = o?.type == _originType(d.kind) ? o : null;
        return d.copyWith(
          amount: origin?.amount,
          origin: origin,
          payments: [
            for (var i = 0; i < d.payCount; i++) ?byId[Debt.paymentId(d.id, i)],
          ]..sort((a, b) => b.occurredAt.compareTo(a.occurredAt)),
        );
      }(),
  ];
}

/// Bagi [amount] ke catatan [person] yang belum lunas, dari yang paling lama.
List<(Debt, int)> allocateDebtPayment(
    List<Debt> all, String person, DebtKind kind, int amount) {
  final k = Debt.key(person);
  final order = [
    for (final d in all)
      if (d.kind == kind && Debt.key(d.person) == k && !d.settled) d,
  ]..sort((a, b) => a.date.compareTo(b.date));
  final out = <(Debt, int)>[];
  var left = amount;
  for (final d in order) {
    if (left <= 0) break;
    final x = min(left, d.remaining);
    out.add((d, x));
    left -= x;
  }
  return out;
}

/// Hasil mencatat pembayaran: daftar utang baru, transaksi yang perlu
/// disimpan, dan jumlah yang terpakai (kelebihan bayar tidak dicatat).
typedef DebtPayment = ({List<Debt> debts, List<Txn> txns, int used});

/// Bayar/cicil. [accountId] null = hanya menandai, saldo tidak berubah.
DebtPayment buildDebtPayment(
  List<Debt> all,
  String person,
  DebtKind kind,
  int amount, {
  String? accountId,
  required DateTime at,
  Set<String> usedIds = const {},
}) {
  final parts = {
    for (final (d, x) in allocateDebtPayment(all, person, kind, amount)) d.id: x,
  };
  final debts = <Debt>[];
  final txns = <Txn>[];
  for (final d in all) {
    final x = parts[d.id];
    if (x == null) {
      debts.add(d);
    } else if (accountId == null || d.payCount >= Debt.maxPayments) {
      debts.add(d.copyWith(manualPaid: d.manualPaid + x));
    } else {
      // Lewati id yang sudah terpakai (hitungan dari HP lain bisa tertinggal).
      var n = d.payCount;
      while (usedIds.contains(Debt.paymentId(d.id, n))) {
        n++;
      }
      final verb = x < d.remaining ? 'Cicilan utang' : 'Pelunasan utang';
      final t = Txn(
        id: Debt.paymentId(d.id, n),
        type: kind == DebtKind.utang ? TxType.expense : TxType.income,
        amount: x,
        category: kind == DebtKind.utang ? 'bayar_utang' : 'piutang_kembali',
        note: kind == DebtKind.utang ? '$verb ke ${d.person}' : '$verb dari ${d.person}',
        occurredAt: at,
        updatedAt: at,
        accountId: accountId,
      );
      txns.add(t);
      debts.add(d.copyWith(payCount: n + 1, payments: [t, ...d.payments]));
    }
  }
  return (debts: debts, txns: txns, used: parts.values.fold(0, (a, b) => a + b));
}
