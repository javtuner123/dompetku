import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/debts.dart';
import '../services/debt_parser.dart';
import '../state/app_state.dart';
import 'accounts.dart' show RupiahFormatter;
import 'components.dart';

Color debtColor(DebtKind k) => k == DebtKind.utang ? C.coral : C.mint;

/// Ringkasan di Beranda.
class DebtsCard extends StatelessWidget {
  const DebtsCard({super.key});
  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final utang = groupDebts(st.debts, DebtKind.utang).where((p) => !p.settled).toList();
    final piutang = groupDebts(st.debts, DebtKind.piutang).where((p) => !p.settled).toList();
    int sum(List<DebtPerson> l) => l.fold(0, (a, p) => a + p.remaining);
    Widget col(String label, List<DebtPerson> l, Color c) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: T.label(12)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(rp(sum(l)), style: T.display(17, color: c)),
            ),
            Text(l.isEmpty ? 'Tidak ada' : '${l.length} orang',
                style: T.body(12, color: C.muted)),
          ]),
        );
    return Bento(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const DebtsScreen())),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconTile(Icons.handshake_rounded, color: C.peach, size: 42),
          const SizedBox(width: 12),
          Expanded(child: Text('Utang & piutang', style: T.display(15.5))),
          const Icon(Icons.chevron_right_rounded, color: C.muted),
        ]),
        if (utang.isEmpty && piutang.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Catat siapa yang berutang. Bisa lewat suara: "utang Budi 50rb" '
              'atau "Budi pinjam sama saya 50rb".',
              style: T.body(12.5, color: C.muted),
            ),
          )
        else ...[
          const SizedBox(height: 12),
          Row(children: [
            col('Utangku', utang, C.coral),
            col('Piutang (orang ke aku)', piutang, C.mint),
          ]),
        ],
      ]),
    );
  }
}

class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});
  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  DebtKind kind = DebtKind.utang;
  bool showSettled = false;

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
        backgroundColor: C.lime,
        foregroundColor: Colors.black,
        onPressed: () => showDebtEditor(context, kind: kind),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Catat'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: [
            Row(children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: C.surface2, shape: BoxShape.circle),
                  child: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: C.text),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(child: Text('Utang & piutang', style: T.display(26))),
            ]),
            const SizedBox(height: 16),
            SegmentedButton<DebtKind>(
              segments: const [
                ButtonSegment(value: DebtKind.utang, label: Text('Utangku')),
                ButtonSegment(value: DebtKind.piutang, label: Text('Piutang')),
              ],
              selected: {kind},
              onSelectionChanged: (v) => setState(() => kind = v.first),
              showSelectedIcon: false,
            ),
            const SizedBox(height: 14),
            Bento(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  kind == DebtKind.utang
                      ? 'Total yang harus kubayar'
                      : 'Total yang belum dikembalikan ke aku',
                  style: T.label(12.5),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(rp(total), style: T.display(30, color: debtColor(kind))),
                ),
                Text('${open.length} orang', style: T.body(13, color: C.muted)),
              ]),
            ),
            const SizedBox(height: 10),
            if (open.isEmpty)
              Bento(
                padding: const EdgeInsets.all(16),
                child: IconLabel(
                  Icons.check_circle_rounded,
                  kind == DebtKind.utang
                      ? 'Tidak ada utang. Lewat suara: "utang Budi 50rb".'
                      : 'Tidak ada piutang. Lewat suara: "Budi pinjam sama saya 50rb".',
                  style: T.body(13.5, color: C.muted),
                ),
              ),
            for (final p in open) _personTile(p),
            if (settled.isNotEmpty) ...[
              SectionTitle('Sudah lunas (${settled.length})',
                  action: showSettled ? 'Sembunyikan' : 'Tampilkan',
                  onAction: () => setState(() => showSettled = !showSettled)),
              if (showSettled)
                for (final p in settled) _personTile(p),
            ],
          ],
        ),
      ),
    );
  }

  Widget _personTile(DebtPerson p) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Bento(
          onTap: () => _personSheet(p),
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            IconTile(Icons.person_rounded, color: debtColor(p.kind), size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: T.display(16)),
                Text(
                  '${p.items.length} catatan · sejak ${DateFormat('d MMM', 'id_ID').format(p.items.first.date)}',
                  style: T.body(12.5, color: C.muted),
                ),
              ]),
            ),
            p.settled
                ? Chip2('Lunas', icon: Icons.check_rounded, fg: C.mint)
                : Text(rp(p.remaining),
                    style: T.body(15, weight: FontWeight.w700, color: debtColor(p.kind))),
          ]),
        ),
      );

  Future<void> _personSheet(DebtPerson p) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: C.surface,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
        builder: (c) => Consumer<AppState>(builder: (c, st, _) {
          final cur = groupDebts(st.debts, p.kind)
              .where((x) => Debt.key(x.name) == Debt.key(p.name))
              .firstOrNull;
          if (cur == null) return const SizedBox(height: 40);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cur.name, style: T.display(22)),
                Text(
                  cur.settled
                      ? 'Lunas'
                      : '${p.kind == DebtKind.utang ? 'Utangku' : 'Berutang ke aku'}: ${rp(cur.remaining)}',
                  style: T.body(14, color: debtColor(p.kind)),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.4),
                  child: ListView(shrinkWrap: true, children: [
                    for (final d in cur.items.reversed)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${rp(d.amount)}${d.paid > 0 ? ' · dibayar ${rp(d.paid)}' : ''}',
                          style: T.body(14.5, weight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${DateFormat('d MMM yyyy', 'id_ID').format(d.date)}${d.note.isEmpty ? '' : ' · ${d.note}'}',
                          style: T.body(12.5, color: C.muted),
                        ),
                        trailing: IconButton(
                          tooltip: 'Hapus',
                          icon: const Icon(Icons.delete_outline_rounded, color: C.muted),
                          onPressed: () => st.deleteDebt(d.id),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => showDebtEditor(c, kind: p.kind, person: cur.name),
                      child: const Text('Tambah'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (!cur.settled)
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: C.lime, foregroundColor: Colors.black),
                        onPressed: () => showDebtPay(c, cur),
                        child: Text(p.kind == DebtKind.utang ? 'Bayar' : 'Terima bayaran'),
                      ),
                    ),
                ]),
              ],
            ),
          );
        }),
      );
}

/// Catat / konfirmasi utang, piutang, atau pembayarannya.
///
/// Dipakai untuk input manual dan untuk mengecek hasil suara: arah
/// (siapa berutang ke siapa), nama, dan nominal bisa diperbaiki dulu.
/// Mengembalikan true bila tersimpan.
Future<bool> showDebtEditor(
  BuildContext context, {
  DebtKind kind = DebtKind.utang,
  String person = '',
  int? amount,
  bool payment = false,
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
  final name = TextEditingController(text: match ?? person);
  int remainingFor(String n, DebtKind kk) => groupDebts(st.debts, kk)
      .where((p) => Debt.key(p.name) == Debt.key(n))
      .fold(0, (a, p) => a + p.remaining);
  final startAmount = amount ?? (pay ? remainingFor(name.text, k) : null);
  final fmt = NumberFormat.decimalPattern('id_ID');
  final value = TextEditingController(
      text: startAmount == null || startAmount <= 0 ? '' : fmt.format(startAmount));
  final note = TextEditingController();

  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    builder: (c) => StatefulBuilder(builder: (c, set) {
      final n = name.text.trim();
      final v = int.tryParse(value.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      final who = n.isEmpty ? 'Siapa?' : n;
      final summary = switch ((pay, k)) {
        (false, DebtKind.utang) => 'Aku berutang ke $who',
        (false, DebtKind.piutang) => '$who berutang ke aku',
        (true, DebtKind.utang) => 'Aku bayar utang ke $who',
        (true, DebtKind.piutang) => '$who bayar utangnya ke aku',
      };
      final open = pay ? remainingFor(n, k) : 0;
      final suggestions = <String>{
        ...groupDebts(st.debts, k).where((p) => !p.settled).map((p) => p.name),
        if (!pay) ...known,
      }.where((x) => Debt.key(x) != Debt.key(n)).take(8).toList();
      Widget mode(String label, bool p, DebtKind kk) => ChoiceChip(
            label: Text(label),
            selected: pay == p && k == kk,
            onSelected: (_) => set(() {
              pay = p;
              k = kk;
            }),
          );
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(heard == null ? 'Catat utang / piutang' : 'Cek dulu sebelum disimpan',
                  style: T.display(20)),
              if (heard != null) ...[
                const SizedBox(height: 6),
                IconLabel(Icons.mic_rounded, '"$heard"',
                    style: T.body(12.5, color: C.muted)),
              ],
              const SizedBox(height: 12),
              // Kalimat ringkas yang mudah dicek
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: debtColor(k).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: debtColor(k).withValues(alpha: 0.4)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(summary, style: T.display(18, color: n.isEmpty ? C.peach : C.text)),
                  const SizedBox(height: 2),
                  Text(v > 0 ? rp(v) : 'Nominal belum diisi',
                      style: T.body(15, weight: FontWeight.w600, color: debtColor(k))),
                  if (pay && n.isNotEmpty)
                    Text(open > 0 ? 'Sisa sekarang ${rp(open)}' : 'Belum ada catatan yang belum lunas untuk $n',
                        style: T.body(12, color: open > 0 ? C.muted : C.peach)),
                ]),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                mode('Aku berutang', false, DebtKind.utang),
                mode('Dia berutang ke aku', false, DebtKind.piutang),
                mode('Aku bayar utang', true, DebtKind.utang),
                mode('Dia bayar ke aku', true, DebtKind.piutang),
              ]),
              const SizedBox(height: 12),
              TextField(
                controller: name,
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => set(() {}),
                decoration: InputDecoration(
                  labelText: k == DebtKind.utang ? 'Nama orang yang meminjamkan' : 'Nama orang yang berutang',
                  counterText: '',
                ),
              ),
              if (corrected != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Terdengar "$corrected", disamakan dengan $match yang sudah ada.',
                      style: T.body(12, color: C.muted)),
                ),
              if (suggestions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final x in suggestions)
                    ActionChip(
                      label: Text(x),
                      onPressed: () => set(() => name.text = x),
                    ),
                ]),
              ],
              const SizedBox(height: 8),
              TextField(
                controller: value,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahFormatter()],
                onChanged: (_) => set(() {}),
                style: T.display(20),
                decoration: const InputDecoration(labelText: 'Nominal', prefixText: 'Rp '),
              ),
              if (!pay) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: note,
                  maxLength: 60,
                  decoration: const InputDecoration(labelText: 'Catatan (opsional)', counterText: ''),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: C.lime, foregroundColor: Colors.black),
                  onPressed: n.isEmpty || v <= 0 ? null : () => Navigator.pop(c, true),
                  child: Text(n.isEmpty
                      ? 'Isi nama dulu'
                      : (v <= 0 ? 'Isi nominal dulu' : 'Benar, simpan')),
                ),
              ),
            ],
          ),
        ),
      );
    }),
  );
  final n = name.text.trim();
  final v = int.tryParse(value.text.replaceAll(RegExp(r'[^0-9]'), ''));
  final nt = note.text.trim();
  name.dispose();
  value.dispose();
  note.dispose();
  if (ok != true || n.isEmpty || v == null || v <= 0 || v > 1000000000000) return false;
  final msg = pay
      ? await payDebtIntent(st, k, n, v)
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
Future<String> payDebtIntent(AppState st, DebtKind k, String person, int amount) async {
  final used = await st.payDebt(person, k, amount);
  if (used == 0) {
    return k == DebtKind.utang
        ? 'Tidak ada utang ke $person yang belum lunas.'
        : '$person tidak punya utang yang belum lunas.';
  }
  final extra = amount > used ? ' (kelebihan ${rp(amount - used)} diabaikan)' : '';
  return 'Pembayaran ${rp(used)} dicatat untuk $person$extra';
}

Future<void> showDebtPay(BuildContext context, DebtPerson p) async {
  final st = context.read<AppState>();
  final value = TextEditingController(
      text: NumberFormat.decimalPattern('id_ID').format(p.remaining));
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      backgroundColor: C.surface,
      title: Text(
          p.kind == DebtKind.utang ? 'Bayar ke ${p.name}' : '${p.name} membayar',
          style: T.display(20)),
      content: TextField(
        controller: value,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [RupiahFormatter()],
        decoration: InputDecoration(
          prefixText: 'Rp ',
          helperText: 'Sisa ${rp(p.remaining)}',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Batal')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: Colors.black),
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Simpan'),
        ),
      ],
    ),
  );
  final v = int.tryParse(value.text.replaceAll(RegExp(r'[^0-9]'), ''));
  value.dispose();
  if (ok != true || v == null || v <= 0) return;
  final msg = await payDebtIntent(st, p.kind, p.name, v);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
