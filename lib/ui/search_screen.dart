import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../services/history_search.dart';
import '../data/models.dart';
import '../services/insights.dart';
import '../state/app_state.dart';
import 'accounts.dart' show AccountField;
import 'add_sheet.dart';
import 'components.dart';
import 'transfers_ui.dart';

/// Kotak yang tampak seperti kolom cari dan membuka layar pencarian.
class SearchBox extends StatelessWidget {
  final SearchKind kind;
  const SearchBox({super.key, this.kind = SearchKind.all});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Material(
          color: C.surface2,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => SearchScreen(kind: kind))),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(children: [
                Icon(Icons.search_rounded, size: 22, color: C.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Cari catatan', style: T.body(15, color: C.muted)),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Cari di semua catatan, dari bulan apa pun.
class SearchScreen extends StatefulWidget {
  final SearchKind kind;
  const SearchScreen({super.key, this.kind = SearchKind.all});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _text = TextEditingController();
  late SearchKind _kind = widget.kind;
  String? _account;

  static const _labels = {
    SearchKind.all: 'Semua',
    SearchKind.expense: 'Pengeluaran',
    SearchKind.income: 'Pemasukan',
    SearchKind.transfer: 'Pindah saldo',
  };

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final found = HistorySearch(_text.text).run(
      st.txns,
      st.transfers,
      accountName: st.accountName,
      kind: _kind,
      accountId: _account,
    );
    final hits = [for (final e in found) ?e.txn];
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Row(children: [
              IconButton(
                tooltip: 'Kembali',
                padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.arrow_back_rounded, color: C.text),
              ),
              Expanded(
                child: TextField(
                  controller: _text,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  style: T.body(16),
                  decoration: InputDecoration(
                    hintText: 'Molen, GoPay, atau 25 ribu',
                    suffixIcon: _text.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Hapus tulisan',
                            onPressed: () => setState(_text.clear),
                            icon: Icon(Icons.close_rounded, color: C.muted),
                          ),
                  ),
                ),
              ),
            ]),
          ),
          Expanded(
            child: ListView.builder(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 40),
              itemCount: found.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) return _filters(st, found.length, hits);
                final e = found[i - 1];
                final first = i == 1 || !sameDay(found[i - 2].at, e.at);
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (first)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 18, 0, 4),
                      child: Text(dayHeading(e.at), style: T.label(13)),
                    ),
                  if (e.txn != null)
                    TxTile(e.txn!, onTap: () => showEditSheet(context, e.txn!))
                  else
                    TransferTile(e.transfer!),
                ]);
              },
            ),
          ),
        ]),
      ),
    );
  }

  Widget _filters(AppState st, int count, List<Txn> hits) {
    final inn = Insights.sumOf(hits, TxType.income);
    final out = Insights.sumOf(hits, TxType.expense);
    final loanNote = Insights.loanNote(hits);
    final filtered =
        _text.text.trim().isNotEmpty || _account != null || _kind != SearchKind.all;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final e in _labels.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: _kind == e.key,
            onSelected: (_) => setState(() => _kind = e.key),
          ),
      ]),
      if (st.accounts.isNotEmpty) ...[
        const SizedBox(height: 10),
        AccountField(
          label: 'Rekening',
          selected: _account,
          noneLabel: 'Semua rekening',
          onChanged: (id) => setState(() => _account = id),
        ),
      ],
      const SizedBox(height: 16),
      if (count == 0)
        EmptyState(
          Icons.search_off_rounded,
          filtered ? 'Tidak ketemu' : 'Belum ada catatan',
          filtered
              ? 'Coba kata yang lebih pendek, atau pilih Semua dan Semua rekening.'
              : 'Catatanmu akan bisa dicari di sini.',
        )
      else ...[
        Text('$count catatan', style: T.body(15, weight: FontWeight.w600)),
        if (out > 0) Text('Keluar ${rp(out)}', style: T.body(13.5, color: C.muted)),
        if (inn > 0) Text('Masuk ${rp(inn)}', style: T.body(13.5, color: C.muted)),
        if (loanNote != null)
          Text(loanNote, style: T.body(13.5, color: C.muted)),
      ],
    ]);
  }
}
