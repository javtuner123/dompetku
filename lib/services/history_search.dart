import '../data/models.dart';
import '../data/transfers.dart';

enum SearchKind { all, expense, income, transfer }

/// Satu baris hasil: transaksi biasa atau pindah saldo.
class HistoryEntry {
  final Txn? txn;
  final Transfer? transfer;
  const HistoryEntry.txn(Txn this.txn) : transfer = null;
  const HistoryEntry.transfer(Transfer this.transfer) : txn = null;

  DateTime get at => txn?.occurredAt ?? transfer!.at;
}

/// Pencarian riwayat di HP: semua kata harus cocok dengan keterangan,
/// kategori, rekening, bulan, tahun, atau nominalnya.
class HistorySearch {
  final List<String> _words;
  final List<int> _amounts;
  const HistorySearch._(this._words, this._amounts);

  static const _months = [
    'januari', 'februari', 'maret', 'april', 'mei', 'juni', 'juli',
    'agustus', 'september', 'oktober', 'november', 'desember',
  ];
  static const _skip = {'di', 'ke', 'dari', 'pakai', 'pake', 'yang', 'dan', 'rp'};
  static final _short =
      RegExp(r'\b(?:rp\.?\s*)?(\d+(?:[.,]\d{1,2})?)\s*(ribu|rebu|rb|k|juta|jt)\b');

  factory HistorySearch(String input) {
    final amounts = <int>[];
    final rest = input
        .toLowerCase()
        // "25 ribu", "1,5 juta"
        .replaceAllMapped(_short, (m) {
          final unit = m[2]!.startsWith('j') ? 1000000 : 1000;
          amounts.add((double.parse(m[1]!.replaceAll(',', '.')) * unit).round());
          return ' ';
        })
        // "25.000" jadi "25000"
        .replaceAllMapped(
            RegExp(r'\d{1,3}(?:\.\d{3})+\b'), (m) => m[0]!.replaceAll('.', ''))
        .replaceAllMapped(RegExp(r'\brp\.?(\d)'), (m) => m[1]!);
    return HistorySearch._([
      for (final w in rest.split(RegExp(r'[^a-z0-9]+')))
        if (w.isNotEmpty && !_skip.contains(w)) w,
    ], amounts);
  }

  bool get isEmpty => _words.isEmpty && _amounts.isEmpty;

  bool _match(String text, int amount, DateTime at) {
    if (_amounts.any((a) => a != amount)) return false;
    if (_words.isEmpty) return true;
    final hay = '$text ${_months[at.month - 1]}'.toLowerCase();
    final parts = hay.split(RegExp(r'[^a-z0-9]+'));
    for (final w in _words) {
      final n = int.tryParse(w);
      final ok = n != null
          ? n == amount ||
              (w.length >= 3 && '$amount'.startsWith(w)) ||
              n == at.year ||
              n == at.day ||
              parts.contains(w)
          // Potongan pendek hanya dicocokkan ke awal kata.
          : w.length >= 3
              ? hay.contains(w)
              : parts.any((p) => p.startsWith(w));
      if (!ok) return false;
    }
    return true;
  }

  /// Hasil terbaru dulu.
  List<HistoryEntry> run(
    List<Txn> txns,
    List<Transfer> transfers, {
    required String Function(String? id) accountName,
    SearchKind kind = SearchKind.all,
    String? accountId,
  }) =>
      [
        if (kind != SearchKind.transfer)
          for (final t in txns)
            if ((kind == SearchKind.all ||
                    t.isExpense == (kind == SearchKind.expense)) &&
                (accountId == null || t.accountId == accountId) &&
                _match(
                  '${t.note} ${t.cat.name} '
                  '${t.accountId == null ? '' : accountName(t.accountId)}',
                  t.amount,
                  t.occurredAt,
                ))
              HistoryEntry.txn(t),
        if (kind == SearchKind.all || kind == SearchKind.transfer)
          for (final x in transfers)
            if ((accountId == null ||
                    x.fromId == accountId ||
                    x.toId == accountId) &&
                _match(
                  'pindah saldo transfer ${x.note} '
                  '${accountName(x.fromId)} ${accountName(x.toId)}',
                  x.amount,
                  x.at,
                ))
              HistoryEntry.transfer(x),
      ]..sort((a, b) => b.at.compareTo(a.at));
}
