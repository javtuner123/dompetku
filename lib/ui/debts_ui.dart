import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/debts.dart';
import '../services/debt_parser.dart';
import '../state/app_state.dart';
import 'accounts.dart' show AccountField, RupiahFormatter;
import 'add_sheet.dart' show showEditSheet;
import 'components.dart';

Color debtColor(DebtKind k) => k == DebtKind.utang ? C.coral : C.mint;

String _date(DateTime d) => DateFormat('d MMM yyyy', 'id_ID').format(d);
int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
String _dots(int v) => NumberFormat.decimalPattern('id_ID').format(v);

const _keepBalance = 'Jangan ubah saldo';
String _accountLabel(DebtKind k) =>
    k == DebtKind.utang ? 'Bayar dari rekening' : 'Masuk ke rekening';

/// Penjelasan langsung saat nominal pembayaran diketik.
(String, Color) _payHint(int amount, int open) {
  if (amount <= 0) return ('Sisa ${rp(open)}. Boleh dibayar sebagian.', C.muted);
  if (amount > open) {
    return ('Lebih ${rp(amount - open)} dari sisa. Yang dicatat ${rp(open)}.', C.peach);
  }
  if (amount == open) return ('Lunas setelah pembayaran ini.', C.mint);
  return ('Dicatat sebagai cicilan. Sisa nanti ${rp(open - amount)}.', C.muted);
}

class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});
  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  late DebtKind kind = _firstKind(context.read<AppState>().debts);
  bool showSettled = false;

  /// Buka tab yang ada isinya.
  static DebtKind _firstKind(List<Debt> all) {
    bool has(DebtKind k) => all.any((d) => d.kind == k && !d.settled);
    return !has(DebtKind.utang) && has(DebtKind.piutang)
        ? DebtKind.piutang
        : DebtKind.utang;
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final people = groupDebts(st.debts, kind);
    final open = people.where((p) => !p.settled).toList();
    final settled = people.where((p) => p.settled).toList();
    final total = open.fold(0, (a, p) => a + p.remaining);

    return Scaffold(
      backgroundColor: C.bg,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.accent,
        foregroundColor: Colors.black,
        elevation: 0,
        onPressed: () => showDebtEditor(context, kind: kind),
        icon: const Icon(Icons.add_rounded),
        label: Text(kind == DebtKind.utang ? 'Catat utang' : 'Catat piutang',
            style: T.body(15, weight: FontWeight.w600, color: Colors.black)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: [
            const BackHeader('Utang & piutang'),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<DebtKind>(
                segments: const [
                  ButtonSegment(value: DebtKind.utang, label: Text('Aku berutang')),
                  ButtonSegment(value: DebtKind.piutang, label: Text('Orang berutang')),
                ],
                selected: {kind},
                onSelectionChanged: (v) => setState(() => kind = v.first),
                showSelectedIcon: false,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              kind == DebtKind.utang ? 'Yang harus kubayar' : 'Yang belum dikembalikan',
              style: T.label(13.5),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(rp(total), style: T.display(32)),
            ),
            const SizedBox(height: 18),
            if (open.isEmpty)
              EmptyState(
                Icons.handshake_rounded,
                kind == DebtKind.utang ? 'Tidak ada utang' : 'Tidak ada piutang',
                kind == DebtKind.utang
                    ? 'Bisa juga diucapkan dari tombol +: "utang Budi 50 ribu".'
                    : 'Bisa juga diucapkan dari tombol +: "Budi pinjam ke aku 50 ribu".',
              )
            else
              _people(open),
            if (settled.isNotEmpty) ...[
              SectionTitle('Sudah lunas (${settled.length})',
                  action: showSettled ? 'Sembunyikan' : 'Tampilkan',
                  onAction: () => setState(() => showSettled = !showSettled)),
              if (showSettled) _people(settled),
            ],
          ],
        ),
      ),
    );
  }

  Widget _people(List<DebtPerson> l) => Bento(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (final (i, p) in l.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: C.stroke),
            _personRow(p),
          ],
        ]),
      );

  Widget _personRow(DebtPerson p) {
    final total = p.items.fold(0, (a, d) => a + d.amount);
    final paid = total - p.remaining;
    return InkWell(
      onTap: () => showDebtPerson(context, p),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(16, weight: FontWeight.w600)),
              Text(
                p.settled
                    ? 'Lunas, total ${rp(total)}'
                    : paid > 0
                        ? 'Sudah dicicil ${rp(paid)}'
                        : 'Sejak ${_date(p.items.first.date)}',
                style: T.body(13, color: C.muted),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          if (p.settled)
            const Icon(Icons.check_rounded, color: C.mint, size: 20)
          else
            Text(rp(p.remaining),
                style: T.body(15.5, weight: FontWeight.w600, color: debtColor(p.kind))),
          const Icon(Icons.chevron_right_rounded, color: C.faint),
        ]),
      ),
    );
  }
}

/// Rincian satu orang: sisa, catatan, dan riwayat cicilannya.
Future<void> showDebtPerson(BuildContext context, DebtPerson p) => showAppSheet(
      context,
      (c) {
        final st = c.watch<AppState>();
        final cur = groupDebts(st.debts, p.kind)
            .where((x) => Debt.key(x.name) == Debt.key(p.name))
            .firstOrNull;
        if (cur == null) {
          return Text('Catatan ${p.name} sudah dihapus.', style: T.body(14, color: C.muted));
        }
        final mine = p.kind == DebtKind.utang;
        final total = cur.items.fold(0, (a, d) => a + d.amount);
        final paid = total - cur.remaining;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(cur.name, style: T.display(21)),
          const SizedBox(height: 14),
          Text(
            cur.settled ? 'Lunas' : (mine ? 'Sisa utangku' : 'Sisa utangnya ke aku'),
            style: T.label(13.5, color: cur.settled ? C.mint : C.muted),
          ),
          Text(rp(cur.remaining), style: T.display(30)),
          if (paid > 0) ...[
            const SizedBox(height: 10),
            ProgressLine(paid / total, color: C.mint),
            const SizedBox(height: 6),
            Text('Sudah dibayar ${rp(paid)} dari ${rp(total)}', style: T.label(13)),
          ],
          const SizedBox(height: 18),
          for (final d in cur.items.reversed) _debtRow(c, st, d),
          const SizedBox(height: 14),
          if (!cur.settled) ...[
            PrimaryButton(mine ? 'Bayar atau cicil' : 'Terima pembayaran',
                () => showDebtPay(c, cur)),
            const SizedBox(height: 4),
          ],
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => showDebtEditor(c, kind: p.kind, person: cur.name),
              child: Text(mine ? 'Tambah utang ke ${cur.name}' : 'Tambah utang ${cur.name}'),
            ),
          ),
        ]);
      },
    );

Widget _debtRow(BuildContext c, AppState st, Debt d) {
  final mine = d.kind == DebtKind.utang;
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Divider(height: 1, color: C.stroke),
    const SizedBox(height: 4),
    Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.note.isEmpty ? (mine ? 'Pinjam uang' : 'Meminjamkan uang') : d.note,
              style: T.body(15, weight: FontWeight.w600)),
          Text(_date(d.date), style: T.body(13, color: C.muted)),
        ]),
      ),
      Text(rp(d.amount), style: T.body(15, weight: FontWeight.w600)),
      IconButton(
        tooltip: 'Hapus catatan',
        icon: const Icon(Icons.delete_outline_rounded, color: C.muted, size: 21),
        onPressed: () async {
          final ok = await confirmDelete(
            c,
            title: 'Hapus catatan ini?',
            body: '${rp(d.amount)}, ${_date(d.date)}.'
                '${d.payments.isEmpty ? '' : ' Transaksi pembayarannya tetap ada di riwayat.'}',
          );
          if (ok) await st.deleteDebt(d.id);
        },
      ),
    ]),
    for (final t in d.payments)
      InkWell(
        onTap: () => showEditSheet(c, t),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(children: [
            Expanded(
              child: Text(
                '${mine ? 'Dibayar' : 'Diterima'} ${_date(t.occurredAt)}'
                '${st.accountById(t.accountId) == null ? '' : ', ${st.accountById(t.accountId)!.name}'}',
                style: T.body(13.5, color: C.muted),
              ),
            ),
            Text(rp(t.amount), style: T.body(13.5, color: C.mint)),
            const Icon(Icons.chevron_right_rounded, color: C.faint, size: 20),
          ]),
        ),
      ),
    if (d.manualPaid > 0)
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 34, 10),
        child: Row(children: [
          Expanded(
            child: Text('Dibayar tanpa mengubah saldo',
                style: T.body(13.5, color: C.muted)),
          ),
          Text(rp(d.manualPaid), style: T.body(13.5, color: C.mint)),
        ]),
      ),
    const SizedBox(height: 6),
  ]);
}

/// Catat / konfirmasi utang, piutang, atau pembayarannya.
///
/// Dipakai untuk input manual dan untuk mengecek hasil suara: arah
/// (siapa berutang ke siapa), nama, nominal, dan rekening bisa diperbaiki
/// dulu. Mengembalikan true bila tersimpan.
Future<bool> showDebtEditor(
  BuildContext context, {
  DebtKind kind = DebtKind.utang,
  String person = '',
  int? amount,
  bool payment = false,
  String? accountId,
  String? heard, // kalimat asli dari suara/ketik, untuk ditampilkan
}) async {
  final st = context.read<AppState>();
  final m = ScaffoldMessenger.maybeOf(context);
  final known = {
    for (final d in st.debts) Debt.key(d.person): d.person,
  }.values.toList();
  // Samakan dengan nama yang sudah ada bila mirip ("Andy" -> "Andi").
  final match = DebtParser.closestName(person, known);
  final corrected = match != null && match != person ? person : null;
  var k = payment ? resolvePaymentKind(st.debts, match ?? person, kind) : kind;
  var pay = payment;
  String? acc = accountId ?? st.activeDefaultAccountId;
  final name = TextEditingController(text: match ?? person);
  int remainingFor(String n, DebtKind kk) => groupDebts(st.debts, kk)
      .where((p) => Debt.key(p.name) == Debt.key(n))
      .fold(0, (a, p) => a + p.remaining);
  final startAmount = amount ?? (pay ? remainingFor(name.text, k) : null);
  final value = TextEditingController(
      text: startAmount == null || startAmount <= 0 ? '' : _dots(startAmount));
  final note = TextEditingController();

  final ok = await showAppSheet<bool>(
    context,
    (_) => StatefulBuilder(builder: (c, set) {
      final n = name.text.trim();
      final v = _digits(value.text);
      final who = n.isEmpty ? 'dia' : n;
      final open = pay ? remainingFor(n, k) : 0;
      final suggestions = <String>{
        ...groupDebts(st.debts, k).where((p) => !p.settled).map((p) => p.name),
        if (!pay) ...known,
      }.where((x) => Debt.key(x) != Debt.key(n)).take(4).toList();
      final nothingOpen = pay && n.isNotEmpty && open == 0;
      Widget two<V>(V sel, Map<V, String> options, ValueChanged<V> onPick) => SizedBox(
            width: double.infinity,
            child: SegmentedButton<V>(
              showSelectedIcon: false,
              segments: [
                for (final e in options.entries)
                  ButtonSegment(value: e.key, label: Text(e.value)),
              ],
              selected: {sel},
              onSelectionChanged: (s) => set(() => onPick(s.first)),
            ),
          );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heard == null ? 'Catatan baru' : 'Sudah benar?', style: T.display(21)),
          if (heard != null) ...[
            const SizedBox(height: 4),
            Text('Kamu bilang: "$heard"', style: T.body(13.5, color: C.muted)),
          ],
          const SizedBox(height: 16),
          // Hasil suara bisa salah jenis; input manual selalu catatan baru.
          if (heard != null) ...[
            two(pay, const {false: 'Utang baru', true: 'Pembayaran'}, (x) => pay = x),
            const SizedBox(height: 8),
          ],
          two(
            k,
            pay
                ? {DebtKind.utang: 'Aku bayar', DebtKind.piutang: 'Dia bayar'}
                : {DebtKind.utang: 'Aku berutang', DebtKind.piutang: 'Dia berutang'},
            (x) => k = x,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: name,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => set(() {}),
            decoration: InputDecoration(
              labelText: switch ((pay, k)) {
                (false, DebtKind.utang) => 'Berutang ke siapa',
                (false, DebtKind.piutang) => 'Siapa yang berutang',
                (true, DebtKind.utang) => 'Bayar ke siapa',
                (true, DebtKind.piutang) => 'Siapa yang bayar',
              },
              counterText: '',
              helperText: corrected == null
                  ? null
                  : 'Terdengar "$corrected", disamakan dengan $match.',
            ),
          ),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final x in suggestions)
                ActionChip(
                  label: Text(x),
                  onPressed: () => set(() => name.text = x),
                ),
            ]),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: value,
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahFormatter()],
            onChanged: (_) => set(() {}),
            style: T.display(20),
            decoration: const InputDecoration(labelText: 'Nominal', prefixText: 'Rp '),
          ),
          const SizedBox(height: 10),
          if (pay) ...[
            if (nothingOpen)
              Text('Tidak ada catatan $n yang belum lunas.',
                  style: T.body(13, color: C.peach))
            else if (n.isNotEmpty)
              Text(_payHint(v, open).$1, style: T.body(13, color: _payHint(v, open).$2)),
            const SizedBox(height: 12),
            AccountField(
              label: _accountLabel(k),
              selected: acc,
              noneLabel: _keepBalance,
              onChanged: (id) => set(() => acc = id),
            ),
          ] else
            TextField(
              controller: note,
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                  labelText: 'Untuk apa (opsional)', counterText: ''),
            ),
          const SizedBox(height: 18),
          PrimaryButton(
            switch ((pay, k)) {
              (false, DebtKind.utang) => 'Simpan, aku berutang ke $who',
              (false, DebtKind.piutang) => 'Simpan, $who berutang ke aku',
              (true, DebtKind.utang) => 'Simpan, aku bayar ke $who',
              (true, DebtKind.piutang) => 'Simpan, $who bayar ke aku',
            },
            n.isEmpty || v <= 0 || nothingOpen ? null : () => Navigator.pop(c, true),
          ),
        ],
      );
    }),
  );
  final n = name.text.trim();
  final v = _digits(value.text);
  final nt = note.text.trim();
  if (ok != true || n.isEmpty || v <= 0 || v > 1000000000000) return false;
  final msg = pay
      ? await payDebtIntent(st, k, n, v, accountId: acc)
      : await saveDebtIntent(st, k, n, v, note: nt);
  m?.showSnackBar(SnackBar(content: Text(msg)));
  return true;
}

/// Simpan utang/piutang baru; kembalikan pesan untuk pengguna.
Future<String> saveDebtIntent(AppState st, DebtKind k, String person, int amount,
    {String note = ''}) async {
  final ok = await st.saveDebt(Debt(
    id: const Uuid().v4(),
    person: person,
    kind: k,
    amount: amount,
    note: note,
    date: DateTime.now(),
  ));
  if (!ok) return 'Daftar penuh (${Debt.maxItems}). Hapus catatan yang sudah lunas dulu.';
  return k == DebtKind.utang
      ? 'Tercatat: utang ke $person ${rp(amount)}'
      : 'Tercatat: $person berutang ${rp(amount)}';
}

/// Catat pembayaran; kembalikan pesan untuk pengguna.
Future<String> payDebtIntent(AppState st, DebtKind k, String person, int amount,
    {String? accountId}) async {
  final used = await st.payDebt(person, k, amount, accountId: accountId);
  if (used == 0) {
    return k == DebtKind.utang
        ? 'Tidak ada utang ke $person yang belum lunas.'
        : '$person tidak punya utang yang belum lunas.';
  }
  final left = groupDebts(st.debts, k)
      .where((p) => Debt.key(p.name) == Debt.key(person))
      .fold(0, (a, p) => a + p.remaining);
  final acc = st.accountById(accountId);
  final where = acc == null
      ? ' dicatat'
      : (k == DebtKind.utang ? ' dibayar dari ${acc.name}' : ' masuk ke ${acc.name}');
  return '${rp(used)}$where. ${left == 0 ? 'Lunas.' : 'Sisa ${rp(left)}.'}';
}

/// Bayar penuh atau cicil untuk satu orang.
Future<void> showDebtPay(BuildContext context, DebtPerson p) async {
  final st = context.read<AppState>();
  final m = ScaffoldMessenger.maybeOf(context);
  final full = _dots(p.remaining);
  final value = TextEditingController(text: full)
    ..selection = TextSelection(baseOffset: 0, extentOffset: full.length);
  String? acc = st.activeDefaultAccountId;
  final ok = await showAppSheet<bool>(
    context,
    (_) => StatefulBuilder(builder: (c, set) {
      final v = _digits(value.text);
      final (hint, color) = _payHint(v, p.remaining);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          p.kind == DebtKind.utang ? 'Bayar utang ke ${p.name}' : '${p.name} bayar utang',
          style: T.display(21),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: value,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [RupiahFormatter()],
          onChanged: (_) => set(() {}),
          style: T.display(24),
          decoration: const InputDecoration(labelText: 'Nominal', prefixText: 'Rp '),
        ),
        const SizedBox(height: 8),
        Text(hint, style: T.body(13.5, color: color)),
        const SizedBox(height: 14),
        AccountField(
          label: _accountLabel(p.kind),
          selected: acc,
          noneLabel: _keepBalance,
          onChanged: (id) => set(() => acc = id),
        ),
        const SizedBox(height: 18),
        PrimaryButton('Simpan pembayaran', v <= 0 ? null : () => Navigator.pop(c, true)),
      ]);
    }),
  );
  final v = _digits(value.text);
  if (ok != true || v <= 0) return;
  final msg = await payDebtIntent(st, p.kind, p.name, v, accountId: acc);
  m?.showSnackBar(SnackBar(content: Text(msg)));
}
