import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/debts.dart';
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

/// Catat utang/piutang baru.
Future<void> showDebtEditor(BuildContext context,
    {DebtKind kind = DebtKind.utang, String person = '', int? amount}) async {
  final st = context.read<AppState>();
  final m = ScaffoldMessenger.maybeOf(context);
  final name = TextEditingController(text: person);
  final value = TextEditingController(
      text: amount == null ? '' : NumberFormat.decimalPattern('id_ID').format(amount));
  final note = TextEditingController();
  var k = kind;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Catat utang / piutang', style: T.display(20)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              ChoiceChip(
                label: const Text('Aku berutang'),
                selected: k == DebtKind.utang,
                onSelected: (_) => set(() => k = DebtKind.utang),
              ),
              ChoiceChip(
                label: const Text('Dia berutang ke aku'),
                selected: k == DebtKind.piutang,
                onSelected: (_) => set(() => k = DebtKind.piutang),
              ),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: name,
              maxLength: 40,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(hintText: 'Nama orang', counterText: ''),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: value,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahFormatter()],
              style: T.display(20),
              decoration: const InputDecoration(hintText: 'Nominal', prefixText: 'Rp '),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: note,
              maxLength: 60,
              decoration: const InputDecoration(hintText: 'Catatan (opsional)', counterText: ''),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: C.lime, foregroundColor: Colors.black),
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Simpan'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  final n = name.text.trim();
  final v = int.tryParse(value.text.replaceAll(RegExp(r'[^0-9]'), ''));
  final nt = note.text.trim();
  name.dispose();
  value.dispose();
  note.dispose();
  if (ok != true) return;
  if (n.isEmpty || v == null || v <= 0 || v > 1000000000000) {
    m?.showSnackBar(const SnackBar(content: Text('Isi nama dan nominal.')));
    return;
  }
  final saved = await saveDebtIntent(st, k, n, v, note: nt);
  m?.showSnackBar(SnackBar(content: Text(saved)));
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
