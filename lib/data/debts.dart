import 'dart:math';

import 'package:uuid/uuid.dart';

import 'models.dart';

/// utang = saya berutang ke orang; piutang = orang berutang ke saya.
enum DebtKind { utang, piutang }

class Debt {
  static const maxItems = 60;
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
    this.note = '',
    required this.date,
  });

  static String paymentId(String debtId, int n) =>
      const Uuid().v5(Namespace.url.value, 'dompetku:debt:$debtId:$n');

  int get paid =>
      min(amount, manualPaid + payments.fold(0, (a, t) => a + t.amount));
  int get remaining => max(0, amount - paid);
  bool get settled => remaining == 0;

  Debt copyWith({int? manualPaid, int? payCount, List<Txn>? payments}) => Debt(
        id: id,
        person: person,
        kind: kind,
        amount: amount,
        manualPaid: manualPaid ?? this.manualPaid,
        payCount: payCount ?? this.payCount,
        payments: payments ?? this.payments,
        note: note,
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
        'd': '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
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
      ? o.map(fromJson).whereType<Debt>().take(maxItems).toList()
      : const [];

  static String key(String person) => person.trim().toLowerCase();
}

/// Ringkasan per orang.
class DebtPerson {
  final String name;
  final DebtKind kind;
  final List<Debt> items;
  const DebtPerson(this.name, this.kind, this.items);
  int get remaining => items.fold(0, (a, d) => a + d.remaining);
  bool get settled => remaining == 0;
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

/// Lengkapi tiap utang dengan transaksi pembayarannya (terbaru di depan).
List<Debt> attachDebtPayments(List<Debt> all, List<Txn> txns) {
  if (all.every((d) => d.payCount == 0)) return all;
  final byId = {for (final t in txns) t.id: t};
  return [
    for (final d in all)
      d.payCount == 0
          ? d
          : d.copyWith(payments: [
              for (var i = 0; i < d.payCount; i++) ?byId[Debt.paymentId(d.id, i)],
            ]..sort((a, b) => b.occurredAt.compareTo(a.occurredAt))),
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
