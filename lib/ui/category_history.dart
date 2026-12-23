import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/categories.dart';
import '../data/models.dart';
import '../services/insights.dart';
import '../state/app_state.dart';
import 'accounts.dart' show AccountField;
import 'add_sheet.dart';
import 'components.dart';
import 'range_sheet.dart';
import 'transfers_ui.dart' show dayHeading;

/// Pilihan di luar kategori biasa.
const allSpending = '_keluar', allIncome = '_masuk';

/// Penyaring riwayat. Yang null berarti semua; ketiganya bisa digabung.
class TxnFilter {
  final String? category, accountId;
  final DateTimeRange? range;
  const TxnFilter({this.category, this.accountId, this.range});

  bool get isEmpty => category == null && accountId == null && range == null;

  bool matches(Txn t) =>
      switch (category) {
        null => true,
        allSpending => t.isExpense,
        allIncome => !t.isExpense,
        final c => t.cat.key == c,
      } &&
      (accountId == null || t.accountId == accountId) &&
      (range == null || inRange(t.occurredAt, range!));

  /// Yang cocok, terbaru di atas.
  List<Txn> apply(List<Txn> all) =>
      all.where(matches).toList()..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
}

/// Hari pertama dan terakhir ikut dihitung.
bool inRange(DateTime at, DateTimeRange r) {
  final d = dayOnly(at);
  return !d.isBefore(dayOnly(r.start)) && !d.isAfter(dayOnly(r.end));
}

String categoryLabel(String? c) => switch (c) {
      null => 'Semua kategori',
      allSpending => 'Semua pengeluaran',
      allIncome => 'Semua pemasukan',
      _ => categoryOf(c).name,
    };

/// "Keluar Rp 45.000 dari 3 transaksi"
String sumLine(List<Txn> list) {
  // Satu jenis utang piutang dipilih: tampilkan jumlahnya apa adanya.
  final loans = list.isNotEmpty && list.every((t) => t.isLoan);
  int sum(TxType type) => loans
      ? list.where((t) => t.type == type).fold(0, (a, t) => a + t.amount)
      : Insights.sumOf(list, type);
  final out = sum(TxType.expense), inn = sum(TxType.income);
  final money = [
    if (out > 0) 'keluar ${rp(out)}',
    if (inn > 0) 'masuk ${rp(inn)}',
  ].join(', ');
  if (money.isEmpty) return '${list.length} transaksi';
  return '${money[0].toUpperCase()}${money.substring(1)} dari ${list.length} transaksi';
}

/// Kolom yang membuka pilihan.
class _Field extends StatelessWidget {
  final String label, value;
  final VoidCallback onTap;
  const _Field(this.label, this.value, this.onTap);
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Material(
          color: C.surface2,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, style: T.label(12.5)),
                    const SizedBox(height: 2),
                    Text(value, style: T.body(15.5, weight: FontWeight.w600)),
                  ]),
                ),
                Icon(Icons.expand_more_rounded, color: C.muted),
              ]),
            ),
          ),
        ),
      );
}

/// Pilih satu kategori. Yang ditawarkan hanya yang pernah dipakai.
class CategoryField extends StatelessWidget {
  final String? selected;
  final ValueChanged<String?> onChanged;
  const CategoryField({super.key, required this.selected, required this.onChanged});

  static const _all = '';

  Future<void> _pick(BuildContext context) async {
    final txns = context.read<AppState>().txns;
    final count = <String, int>{};
    for (final t in txns) {
      count.update(t.cat.key, (n) => n + 1, ifAbsent: () => 1);
    }
    final cats = [
      for (final c in [
        ...expenseCategories,
        ...incomeCategories,
        ...Categories.custom,
        ...debtCategories,
      ])
        if (count.containsKey(c.key) || c.key == selected) c,
    ];
    final id = await showAppSheet<String>(context, (c) {
      Widget row(String id, Widget icon, String name, int? n) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: SizedBox(width: 38, child: Center(child: icon)),
            title: Text(name, style: T.body(15.5, weight: FontWeight.w600)),
            subtitle: n == null ? null : Text('$n transaksi', style: T.label(13)),
            trailing: (selected ?? _all) == id
                ? Icon(Icons.check_rounded, color: C.accent)
                : null,
            onTap: () => Navigator.pop(c, id),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Pilih kategori', style: T.display(19)),
        const SizedBox(height: 8),
        row(_all, Icon(Icons.list_rounded, color: C.muted), categoryLabel(null), null),
        row(allSpending, Icon(Icons.north_east_rounded, color: C.muted),
            categoryLabel(allSpending), null),
        row(allIncome, Icon(Icons.south_west_rounded, color: C.muted),
            categoryLabel(allIncome), null),
        for (final x in cats) row(x.key, EmojiBadge(x, size: 38), x.name, count[x.key] ?? 0),
      ]);
    });
    if (id != null) onChanged(id == _all ? null : id);
  }

  @override
  Widget build(BuildContext context) =>
      _Field('Kategori', categoryLabel(selected), () => _pick(context));
}

/// Kategori, sumber dana, dan tanggal.
class TxnFilterFields extends StatelessWidget {
  final TxnFilter value;
  final ValueChanged<TxnFilter> onChanged;
  const TxnFilterFields({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final hasAccounts = context.select<AppState, bool>((st) => st.accounts.isNotEmpty);
    final v = value;
    return Column(children: [
      CategoryField(
        selected: v.category,
        onChanged: (c) =>
            onChanged(TxnFilter(category: c, accountId: v.accountId, range: v.range)),
      ),
      if (hasAccounts) ...[
        const SizedBox(height: 8),
        AccountField(
          label: 'Sumber dana',
          selected: v.accountId,
          noneLabel: 'Semua sumber dana',
          showBalance: false,
          onChanged: (a) =>
              onChanged(TxnFilter(category: v.category, accountId: a, range: v.range)),
        ),
      ],
      const SizedBox(height: 8),
      _Field(
        'Tanggal',
        v.range == null ? 'Semua tanggal' : rangeLabel(v.range!.start, v.range!.end),
        () async {
          final r = await pickRange(context, v.range);
          if (r != null && context.mounted) {
            onChanged(TxnFilter(category: v.category, accountId: v.accountId, range: r));
          }
        },
      ),
      if (!v.isEmpty)
        TextButton(
          onPressed: () => onChanged(const TxnFilter()),
          child: const Text('Hapus semua filter'),
        ),
    ]);
  }
}

/// Riwayat semua transaksi dengan penyaringnya.
class CategoryHistoryScreen extends StatefulWidget {
  final TxnFilter filter;
  const CategoryHistoryScreen(this.filter, {super.key});
  @override
  State<CategoryHistoryScreen> createState() => _CategoryHistoryScreenState();
}

class _CategoryHistoryScreenState extends State<CategoryHistoryScreen> {
  late TxnFilter _filter = widget.filter;

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final list = _filter.apply(st.txns);
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          itemCount: list.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) return _head(list);
            final t = list[i - 1];
            final first = i == 1 || !sameDay(list[i - 2].occurredAt, t.occurredAt);
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (first)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 18, 0, 4),
                  child: Text(dayHeading(t.occurredAt), style: T.label(13)),
                ),
              TxTile(t, onTap: () => showEditSheet(context, t)),
            ]);
          },
        ),
      ),
    );
  }

  Widget _head(List<Txn> list) {
    final loans = list.every((t) => t.isLoan) ? null : Insights.loanNote(list);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const BackHeader('Riwayat transaksi'),
      const SizedBox(height: 10),
      TxnFilterFields(value: _filter, onChanged: (f) => setState(() => _filter = f)),
      const SizedBox(height: 14),
      if (list.isEmpty)
        const EmptyState(Icons.receipt_long_rounded, 'Tidak ada transaksi',
            'Coba ganti salah satu filternya.')
      else ...[
        Text(sumLine(list), style: T.body(15, weight: FontWeight.w600)),
        if (loans != null) Text(loans, style: T.body(13.5, color: C.muted)),
      ],
    ]);
  }
}
