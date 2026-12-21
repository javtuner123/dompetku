import 'dart:math';

/// utang = saya berutang ke orang; piutang = orang berutang ke saya.
enum DebtKind { utang, piutang }

class Debt {
  static const maxItems = 60;

  final String id;
  final String person;
  final DebtKind kind;
  final int amount;
  final int paid;
  final String note;
  final DateTime date;

  const Debt({
    required this.id,
    required this.person,
    required this.kind,
    required this.amount,
    this.paid = 0,
    this.note = '',
    required this.date,
  });

  int get remaining => max(0, amount - paid);
  bool get settled => remaining == 0;

  Debt copyWith({String? person, DebtKind? kind, int? amount, int? paid, String? note}) => Debt(
        id: id,
        person: person ?? this.person,
        kind: kind ?? this.kind,
        amount: amount ?? this.amount,
        paid: paid ?? this.paid,
        note: note ?? this.note,
        date: date,
      );

  Map<String, Object> toJson() => {
        'id': id,
        'p': person,
        'k': kind.name,
        'a': amount,
        'pd': paid,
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
      paid: o['pd'] is num ? (o['pd'] as num).toInt().clamp(0, amount) : 0,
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

/// Bayar [amount] ke utang/piutang [person], dari yang paling lama.
/// Mengembalikan (daftar baru, jumlah yang terpakai).
(List<Debt>, int) applyDebtPayment(
    List<Debt> all, String person, DebtKind kind, int amount) {
  final k = Debt.key(person);
  final order = [
    for (final d in all)
      if (d.kind == kind && Debt.key(d.person) == k && !d.settled) d,
  ]..sort((a, b) => a.date.compareTo(b.date));
  var left = amount;
  final paid = <String, int>{};
  for (final d in order) {
    if (left <= 0) break;
    final x = min(left, d.remaining);
    paid[d.id] = x;
    left -= x;
  }
  return (
    [for (final d in all) paid.containsKey(d.id) ? d.copyWith(paid: d.paid + paid[d.id]!) : d],
    amount - left,
  );
}
