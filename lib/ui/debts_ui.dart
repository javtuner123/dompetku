import 'dart:math' show min;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/debts.dart';
import '../services/account_words.dart';
import '../services/debt_parser.dart';
import '../state/app_state.dart';
import 'accounts.dart' show AccountField, RupiahFormatter;
import 'add_sheet.dart' show showEditSheet;
import 'components.dart';
import 'voice_sheets.dart' show balanceChange;

Color debtColor(DebtKind k) => k == DebtKind.utang ? C.coral : C.mint;

String _date(DateTime d) => DateFormat('d MMM yyyy', 'id_ID').format(d);
int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
String _dots(int v) => NumberFormat.decimalPattern('id_ID').format(v);

const _keepBalance = 'Jangan ubah saldo';
String _accountLabel(DebtKind k, {bool pay = true}) => switch ((pay, k)) {
      (true, DebtKind.utang) => 'Bayar dari rekening',
      (true, DebtKind.piutang) => 'Masuk ke rekening',
      (false, DebtKind.utang) => 'Uangnya masuk ke rekening',
      (false, DebtKind.piutang) => 'Uangnya dari rekening',
    };

/// Uang masuk ke rekening? Aku berutang dan orang membayar = masuk.
bool _incoming(DebtKind k, bool pay) => (k == DebtKind.utang) != pay;

/// Saldo sebelum dan sesudah disimpan.
List<Widget> _balanceHint(AppState st, String? acc, int change, {required bool pay}) {
  if (acc == AccountField.unset) return const [];
  final a = st.accountById(acc);
  if (a == null && acc != AccountWords.newCashId) {
    return [
      if (st.accounts.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          pay
              ? 'Hanya ditandai sudah dibayar, saldo tetap.'
              : 'Saldo tetap. Cocok untuk utang lama yang uangnya sudah lewat.',
          style: T.body(13, color: C.muted),
        ),
      ],
    ];
  }
  if (change == 0) return const [];
  final now = a == null ? 0 : st.balances[a.id] ?? 0;
  return [
    const SizedBox(height: 8),
    balanceChange(a?.name ?? 'Tunai', now, change),
    if (change < 0 && now + change < 0)
      Text('Saldo ${a?.name ?? 'Tunai'} akan minus.', style: T.body(13, color: C.peach)),
  ];
}

/// Rekening yang tidak disebut harus dipilih user: saldonya akan berubah,
/// jadi tidak diisi diam-diam dengan rekening utama.
String? _askAccount(AppState st) => st.accounts.isEmpty ? null : AccountField.unset;

/// Buatkan rekening Tunai bila itu yang dipilih.
Future<String?> _realAccount(AppState st, String? id) async =>
    id == AccountWords.newCashId ? (await st.addAccount('Tunai', 'cash', 0)).id : id;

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

    return Scaffold(
      backgroundColor: C.bg,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.accent,
        foregroundColor: C.on,
        elevation: 0,
        onPressed: () => showDebtEditor(context, kind: kind),
        icon: const Icon(Icons.add_rounded),
        label: Text(kind == DebtKind.utang ? 'Catat utang' : 'Catat piutang',
            style: T.body(15, weight: FontWeight.w600, color: C.on)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: [
            const BackHeader('Utang & piutang'),
            const SizedBox(height: 12),
            if (st.debts.isNotEmpty) ...[
              _recap(st.debts),
              if (st.debtsLocal) ...[
                const SizedBox(height: 12),
                Text(
                  'Supaya semua riwayatnya tersimpan di cloud, jalankan ulang '
                  'supabase/schema.sql di Supabase.',
                  style: T.body(13.5, color: C.peach),
                ),
              ],
              const SizedBox(height: 20),
            ],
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
            const SizedBox(height: 16),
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

  /// Total, yang sudah dibayar, dan sisanya untuk kedua arah.
  Widget _recap(List<Debt> all) {
    final mine = debtTotals(all, DebtKind.utang);
    final theirs = debtTotals(all, DebtKind.piutang);
    Widget num(int v, TextStyle style) => Expanded(
          flex: 4,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(rp(v), style: style),
          ),
        );
    Widget row(String label, int a, int b, {Color? ca, Color? cb, bool strong = false}) {
      TextStyle style(Color? c) => T.body(strong ? 16 : 14.5,
          weight: strong ? FontWeight.w700 : FontWeight.w500, color: c ?? C.text);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          Expanded(
            flex: 3,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(label, style: T.body(14, color: C.muted)),
            ),
          ),
          const SizedBox(width: 10),
          num(a, style(ca)),
          const SizedBox(width: 14),
          num(b, style(cb)),
        ]),
      );
    }

    Widget head(String s) => Expanded(
          flex: 4,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(s, style: T.label(13, color: C.text)),
          ),
        );
    return Bento(
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          const Spacer(flex: 3),
          const SizedBox(width: 10),
          head('Aku berutang'),
          const SizedBox(width: 14),
          head('Orang berutang'),
        ]),
        const SizedBox(height: 4),
        row('Total', mine.total, theirs.total),
        row('Terbayar', mine.paid, theirs.paid),
        Divider(height: 10, color: C.stroke),
        row('Sisa', mine.remaining, theirs.remaining,
            ca: mine.remaining > 0 ? C.coral : null,
            cb: theirs.remaining > 0 ? C.mint : null,
            strong: true),
      ]),
    );
  }

  Widget _people(List<DebtPerson> l) => Bento(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (final (i, p) in l.indexed) ...[
            if (i > 0) Divider(height: 1, indent: 16, endIndent: 16, color: C.stroke),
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
            Icon(Icons.check_rounded, color: C.mint, size: 20)
          else
            Text(rp(p.remaining),
                style: T.body(15.5, weight: FontWeight.w600, color: debtColor(p.kind))),
          Icon(Icons.chevron_right_rounded, color: C.faint),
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

/// true = saldo dikembalikan, false = saldo tetap, null = tidak jadi.
Future<bool?> _askUndo(BuildContext context, AppState st, Debt d) {
  final o = d.origin!;
  final acc = st.accountById(o.accountId);
  Widget button(BuildContext c, String label, bool? value) => SizedBox(
        width: double.infinity,
        child: value == null
            ? TextButton(onPressed: () => Navigator.pop(c), child: Text(label))
            : OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: C.coral,
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () => Navigator.pop(c, value),
                child: Text(label, textAlign: TextAlign.center),
              ),
      );
  return showAppSheet<bool>(
    context,
    (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Hapus catatan ${rp(d.amount)}?', style: T.display(21)),
      const SizedBox(height: 6),
      Text(
        'Kembalikan saldo kalau ini salah catat. Biarkan saldo kalau uangnya '
        'memang sudah berpindah, misalnya utangnya direlakan.',
        style: T.body(14, color: C.muted),
      ),
      if (acc != null) ...[
        const SizedBox(height: 14),
        Text('Kalau saldo dikembalikan:', style: T.body(13.5, color: C.muted)),
        balanceChange(acc.name, st.balances[acc.id] ?? 0,
            o.isExpense ? o.amount : -o.amount),
      ],
      const SizedBox(height: 18),
      button(c, 'Hapus dan kembalikan saldo', true),
      const SizedBox(height: 8),
      button(c, 'Hapus, saldo tetap', false),
      const SizedBox(height: 4),
      button(c, 'Batal', null),
    ]),
  );
}

Future<bool> _deleteDebt(BuildContext c, AppState st, Debt d) async {
  // Belum ada yang dibayar: mungkin salah catat, jadi saldonya bisa
  // dikembalikan.
  if (d.origin != null && d.paid == 0) {
    final undo = await _askUndo(c, st, d);
    if (undo == null) return false;
    await st.deleteDebt(d, undoBalance: undo);
    return true;
  }
  final ok = await confirmDelete(
    c,
    title: 'Hapus catatan ini?',
    body: '${rp(d.amount)}, ${_date(d.date)}.'
        '${d.payments.isEmpty && d.origin == null ? '' : ' Transaksinya tetap ada di riwayat dan saldo tidak berubah.'}',
  );
  if (ok) await st.deleteDebt(d);
  return ok;
}

/// Betulkan nominal, rekening, atau keterangan yang salah, atau hapus catatannya.
Future<void> showDebtEdit(BuildContext context, Debt d) async {
  final st = context.read<AppState>();
  final m = ScaffoldMessenger.maybeOf(context);
  final value = TextEditingController(text: _dots(d.amount));
  final note = TextEditingController(text: d.note);
  final least = debtPaidRaw(d);
  final was = d.origin?.accountId;
  // Rekening asalnya sudah dihapus: tidak bisa dipindah lagi.
  final canMove = st.accounts.isNotEmpty && (was == null || st.accountById(was) != null);
  var into = was;
  final sign = _incoming(d.kind, false) ? 1 : -1;
  final ok = await showAppSheet<bool>(
    context,
    (_) => StatefulBuilder(builder: (c, set) {
      final v = _digits(value.text);
      final diff = v - d.amount;
      final low = v < least;
      final acc = st.accountById(was);
      final next = st.accountById(into);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          d.kind == DebtKind.utang ? 'Ubah utang ke ${d.person}' : 'Ubah utang ${d.person}',
          style: T.display(21),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: value,
          keyboardType: TextInputType.number,
          inputFormatters: [RupiahFormatter()],
          onChanged: (_) => set(() {}),
          style: T.display(24),
          decoration: const InputDecoration(labelText: 'Nominal utang', prefixText: 'Rp '),
        ),
        const SizedBox(height: 8),
        if (least > 0)
          Text(
            low
                ? 'Sudah dibayar ${rp(least)}, jadi tidak bisa kurang dari itu.'
                : v == least
                    ? 'Lunas dengan nominal ini.'
                    : 'Sudah dibayar ${rp(least)}, sisa ${rp(v - least)}.',
            style: T.body(13.5, color: low ? C.coral : C.muted),
          ),
        if (canMove) ...[
          const SizedBox(height: 6),
          AccountField(
            label: _accountLabel(d.kind, pay: false),
            selected: into,
            noneLabel: _keepBalance,
            onChanged: (id) => set(() => into = id),
          ),
          const SizedBox(height: 6),
        ],
        if (!low && v > 0)
          if (into != was) ...[
            if (acc != null)
              balanceChange(acc.name, st.balances[acc.id] ?? 0, -d.amount * sign),
            if (next != null)
              balanceChange(next.name, st.balances[next.id] ?? 0, v * sign),
          ] else if (diff != 0)
            if (acc != null)
              balanceChange(acc.name, st.balances[acc.id] ?? 0, diff * sign)
            else
              Text('Saldo rekening tidak berubah.', style: T.body(13.5, color: C.muted)),
        const SizedBox(height: 12),
        TextField(
          controller: note,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => set(() {}),
          decoration: const InputDecoration(
              labelText: 'Untuk apa (opsional)', counterText: ''),
        ),
        const SizedBox(height: 18),
        PrimaryButton(
          'Simpan perubahan',
          low || v <= 0 || (diff == 0 && into == was && note.text.trim() == d.note)
              ? null
              : () => Navigator.pop(c, true),
        ),
        Center(
          child: TextButton(
            onPressed: () async {
              if (await _deleteDebt(c, st, d) && c.mounted) Navigator.pop(c);
            },
            child: Text('Hapus catatan', style: T.body(14.5, color: C.coral)),
          ),
        ),
      ]);
    }),
  );
  if (ok != true) return;
  final v = _digits(value.text);
  final saved = await st.updateDebt(d, v, note.text.trim(),
      moveAccount: into != was, accountId: into);
  m?.showSnackBar(SnackBar(
    content: Text(!saved
        ? 'Nominalnya belum bisa disimpan.'
        : v != d.amount
            ? 'Diubah jadi ${rp(v)}.'
            : 'Perubahan disimpan.'),
  ));
}

Widget _debtRow(BuildContext c, AppState st, Debt d) {
  final mine = d.kind == DebtKind.utang;
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Divider(height: 1, color: C.stroke),
    const SizedBox(height: 4),
    Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.note.isEmpty ? (mine ? 'Pinjam uang' : 'Meminjamkan uang') : d.note,
              style: T.body(15, weight: FontWeight.w600)),
          Text(
            [
              _date(d.date),
              if (d.origin != null) st.accountName(d.origin!.accountId),
            ].join(' · '),
            style: T.body(13, color: C.muted),
          ),
        ]),
      ),
      Text(rp(d.amount), style: T.body(15, weight: FontWeight.w600)),
      IconButton(
        tooltip: 'Ubah catatan',
        icon: Icon(Icons.edit_outlined, color: C.muted, size: 21),
        onPressed: () => showDebtEdit(c, d),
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
                '${st.accountById(t.accountId) == null ? '' : ' · ${st.accountById(t.accountId)!.name}'}',
                style: T.body(13.5, color: C.muted),
              ),
            ),
            Text(rp(t.amount), style: T.body(13.5, color: C.mint)),
            Icon(Icons.chevron_right_rounded, color: C.faint, size: 20),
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
  bool noCash = false, // tidak ada uang yang masuk, mis. ditalangin
  DateTime? at,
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
  final newCash = accountId == AccountWords.newCashId && st.accounts.isNotEmpty;
  String? acc = newCash
      ? accountId
      : st.accountById(accountId)?.id ?? (noCash ? null : _askAccount(st));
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
          if (at != null && !sameDay(at, DateTime.now())) ...[
            const SizedBox(height: 4),
            Text('Dicatat untuk ${dayLabel(at)}', style: T.body(13.5, color: C.muted)),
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
          ],
          AccountField(
            label: _accountLabel(k, pay: pay),
            selected: acc,
            noneLabel: _keepBalance,
            newCash: newCash,
            onChanged: (id) => set(() => acc = id),
          ),
          ..._balanceHint(
            st,
            acc,
            (pay ? min(v, open) : v) * (_incoming(k, pay) ? 1 : -1),
            pay: pay,
          ),
          if (!pay) ...[
            const SizedBox(height: 10),
            TextField(
              controller: note,
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                  labelText: 'Untuk apa (opsional)', counterText: ''),
            ),
          ],
          const SizedBox(height: 18),
          PrimaryButton(
            switch ((pay, k)) {
              (false, DebtKind.utang) => 'Simpan, aku berutang ke $who',
              (false, DebtKind.piutang) => 'Simpan, $who berutang ke aku',
              (true, DebtKind.utang) => 'Simpan, aku bayar ke $who',
              (true, DebtKind.piutang) => 'Simpan, $who bayar ke aku',
            },
            n.isEmpty || v <= 0 || nothingOpen || acc == AccountField.unset ? null : () => Navigator.pop(c, true),
          ),
        ],
      );
    }),
  );
  final n = name.text.trim();
  final v = _digits(value.text);
  final nt = note.text.trim();
  if (ok != true || n.isEmpty || v <= 0 || v > 1000000000000) return false;
  final into = await _realAccount(st, acc);
  final msg = pay
      ? await payDebtIntent(st, k, n, v, accountId: into, at: at)
      : await saveDebtIntent(st, k, n, v, note: nt, accountId: into, at: at);
  m?.showSnackBar(SnackBar(content: Text(msg)));
  return true;
}

/// Simpan utang/piutang baru; kembalikan pesan untuk pengguna.
Future<String> saveDebtIntent(AppState st, DebtKind k, String person, int amount,
    {String note = '', String? accountId, DateTime? at}) async {
  await st.saveDebt(
    Debt(
      id: const Uuid().v4(),
      person: person,
      kind: k,
      amount: amount,
      note: note,
      date: at ?? DateTime.now(),
    ),
    accountId: accountId,
    at: at,
  );
  final acc = st.accountById(accountId);
  return k == DebtKind.utang
      ? 'Tercatat: utang ke $person ${rp(amount)}'
          '${acc == null ? '' : ', masuk ke ${acc.name}'}'
      : 'Tercatat: $person berutang ${rp(amount)}'
          '${acc == null ? '' : ', dari ${acc.name}'}';
}

/// Catat pembayaran; kembalikan pesan untuk pengguna.
Future<String> payDebtIntent(AppState st, DebtKind k, String person, int amount,
    {String? accountId, DateTime? at}) async {
  final used =
      await st.payDebt(person, k, amount, accountId: accountId, at: at);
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
  String? acc = _askAccount(st);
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
        ..._balanceHint(st, acc,
            min(v, p.remaining) * (_incoming(p.kind, true) ? 1 : -1), pay: true),
        const SizedBox(height: 18),
        PrimaryButton(
          'Simpan pembayaran',
          v <= 0 || acc == AccountField.unset ? null : () => Navigator.pop(c, true),
        ),
      ]);
    }),
  );
  final v = _digits(value.text);
  if (ok != true || v <= 0) return;
  final msg = await payDebtIntent(st, p.kind, p.name, v, accountId: acc);
  m?.showSnackBar(SnackBar(content: Text(msg)));
}
