import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/goals.dart';
import '../state/app_state.dart';
import 'accounts.dart' show AccountField, RupiahFormatter;
import 'components.dart';

int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

String _start(int? v) => (v ?? 0) > 0 ? rp(v!).replaceFirst('Rp ', '') : '';

Widget _amountField(TextEditingController c, VoidCallback onChanged) => TextField(
      controller: c,
      keyboardType: TextInputType.number,
      inputFormatters: [RupiahFormatter()],
      onChanged: (_) => onChanged(),
      style: T.display(24),
      decoration: const InputDecoration(labelText: 'Nominal', prefixText: 'Rp '),
    );

List<Widget> _heard(String text) => text.isEmpty
    ? const []
    : [
        const SizedBox(height: 4),
        Text('Kamu bilang: "$text"', style: T.body(13.5, color: C.muted)),
      ];

/// Saldo sebelum dan sesudah dipindah.
Widget balanceChange(String name, int now, int change) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(
          child: Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.body(14.5, weight: FontWeight.w600)),
        ),
        const SizedBox(width: 12),
        // Mengecil bila angkanya panjang atau huruf HP diperbesar.
        Expanded(
          flex: 3,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Row(children: [
              Text('${rp(now)} jadi ', style: T.body(13.5, color: C.muted)),
              Text(rp(now + change),
                  style: T.body(14.5,
                      weight: FontWeight.w600,
                      color: change < 0 ? C.coral : C.mint)),
            ]),
          ),
        ),
      ]),
    );

/// Pindah saldo antar rekening sendiri, termasuk tarik tunai.
/// [needsCash]: belum ada rekening tunai, tawarkan untuk membuatnya.
Future<bool> showTransferSheet(
  BuildContext context, {
  String? fromId,
  String? toId,
  int? amount,
  bool needsCash = false,
  DateTime? at,
  String heard = '',
}) async {
  const newCash = '__tunai';
  final st = context.read<AppState>();
  final m = ScaffoldMessenger.maybeOf(context);
  final value = TextEditingController(text: _start(amount));
  var from = st.accountById(fromId)?.id;
  var to = st.accountById(toId)?.id ?? (needsCash ? newCash : null);

  final ok = await showAppSheet<bool>(
    context,
    (_) => StatefulBuilder(builder: (c, set) {
      final v = _digits(value.text);
      final a = st.accountById(from), b = st.accountById(to);
      final same = from != null && from == to;
      final ready = v > 0 && a != null && (b != null || to == newCash) && !same;
      final target = b?.name ?? (to == newCash ? 'Tunai' : '');
      final short = a != null && v > (st.balances[a.id] ?? 0);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          ready ? 'Pindahkan ${rp(v)} dari ${a.name} ke $target?' : 'Pindah saldo',
          style: T.display(21),
        ),
        ..._heard(heard),
        if (at != null && !sameDay(at, DateTime.now())) ...[
          const SizedBox(height: 4),
          Text('Dicatat untuk ${dayLabel(at)}', style: T.body(13.5, color: C.muted)),
        ],
        const SizedBox(height: 16),
        _amountField(value, () => set(() {})),
        const SizedBox(height: 12),
        AccountField(
          label: 'Dari rekening',
          selected: from,
          onChanged: (id) => set(() => from = id),
        ),
        const SizedBox(height: 10),
        AccountField(
          label: 'Ke rekening',
          selected: to == newCash ? null : to,
          noneLabel: needsCash ? 'Tunai (dibuatkan baru)' : null,
          onChanged: (id) => set(() => to = id ?? (needsCash ? newCash : null)),
        ),
        const SizedBox(height: 14),
        if (ready) ...[
          balanceChange(a.name, st.balances[a.id] ?? 0, -v),
          balanceChange(target, b == null ? 0 : st.balances[b.id] ?? 0, v),
          const SizedBox(height: 8),
        ],
        Text(
          same
              ? 'Pilih dua rekening yang berbeda.'
              : short
                  ? 'Saldo ${a.name} akan minus.'
                  : 'Hanya memindah saldo, tidak dihitung sebagai pengeluaran.',
          style: T.body(13.5, color: same || short ? C.peach : C.muted),
        ),
        const SizedBox(height: 18),
        PrimaryButton('Ya, pindahkan', ready ? () => Navigator.pop(c, true) : null),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
        ),
      ]);
    }),
  );
  final v = _digits(value.text);
  final a = st.accountById(from);
  if (ok != true || a == null || v <= 0) return false;
  final b = to == newCash
      ? await st.addAccount('Tunai', 'cash', 0)
      : st.accountById(to);
  if (b == null) return false;
  final done = await st.transfer(a, b, v, at: at);
  if (done == null) {
    m?.showSnackBar(const SnackBar(content: Text('Saldo gagal dipindah. Coba lagi.')));
    return false;
  }
  HapticFeedback.lightImpact();
  m?.showSnackBar(SnackBar(
    content: Text('${rp(v)} dipindah: ${a.name} ke ${b.name}'),
    persist: false,
    action: SnackBarAction(
      label: 'Batalkan',
      textColor: C.accent,
      onPressed: () => st.cancelTransfer(done),
    ),
  ));
  return true;
}

/// Tambah tabungan ke sebuah target.
Future<bool> showGoalDepositSheet(
  BuildContext context, {
  String? goalId,
  String? fromId,
  int? amount,
  String heard = '',
}) async {
  final st = context.read<AppState>();
  final m = ScaffoldMessenger.maybeOf(context);
  final goals = st.settings.goals;
  final value = TextEditingController(text: _start(amount));
  Goal? goal = goals.where((g) => g.id == goalId).firstOrNull;
  var from = st.accountById(fromId ?? st.activeDefaultAccountId)?.id;

  final ok = await showAppSheet<bool>(
    context,
    (_) => StatefulBuilder(builder: (c, set) {
      final v = _digits(value.text);
      final g = goal;
      final pocket = st.accountById(g?.accountId);
      final src = st.accountById(from);
      final same = pocket != null && src?.id == pocket.id;
      final ready = v > 0 && g != null && (pocket == null || (src != null && !same));
      final String hint;
      if (g == null) {
        hint = 'Pilih dulu targetnya.';
      } else if (pocket == null) {
        hint = 'Terkumpul jadi ${rp(st.goalSaved(g) + v)} dari ${rp(g.target)}. '
            'Saldo rekening tidak berubah.';
      } else if (same || src == null) {
        hint = 'Target ini mengikuti saldo ${pocket.name}. Pilih rekening asal uangnya.';
      } else {
        hint = 'Dipindah dari ${src.name} ke ${pocket.name}. Bukan pengeluaran.';
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(g == null ? 'Nabung untuk apa?' : 'Nabung: ${g.name}', style: T.display(21)),
        ..._heard(heard),
        const SizedBox(height: 14),
        if (goals.length > 1) ...[
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final x in goals)
              ChoiceChip(
                label: Text(x.name),
                selected: x.id == g?.id,
                onSelected: (_) => set(() => goal = x),
              ),
          ]),
          const SizedBox(height: 14),
        ],
        _amountField(value, () => set(() {})),
        const SizedBox(height: 12),
        if (pocket != null) ...[
          AccountField(
            label: 'Ambil dari rekening',
            selected: from,
            onChanged: (id) => set(() => from = id),
          ),
          const SizedBox(height: 10),
        ],
        Text(hint, style: T.body(13.5, color: C.muted)),
        const SizedBox(height: 18),
        PrimaryButton('Simpan ke target', ready ? () => Navigator.pop(c, true) : null),
      ]);
    }),
  );
  final v = _digits(value.text);
  final g = goal;
  if (ok != true || g == null || v <= 0) return false;
  final pocket = st.accountById(g.accountId), src = st.accountById(from);
  if (pocket == null) {
    await st.saveGoal(
        g.copyWith(saved: (g.saved + v).clamp(0, Goal.maxAmount)));
  } else if (src != null) {
    await st.transfer(src, pocket, v, note: 'Nabung: ${g.name}');
  }
  HapticFeedback.lightImpact();
  m?.showSnackBar(SnackBar(content: Text('${rp(v)} masuk ke ${g.name}')));
  return true;
}

/// Contoh kalimat yang dimengerti, dikelompokkan menurut tujuannya.
Future<void> showVoiceExamples(BuildContext context) => showAppSheet<void>(
      context,
      (_) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Contoh kalimat', style: T.display(21)),
        const SizedBox(height: 4),
        Text('Berlaku untuk ucapan maupun ketikan.',
            style: T.body(13.5, color: C.muted)),
        for (final (title, lines) in const [
          ('Belanja dan pemasukan', [
            'Kemarin makan siang 25 ribu pakai GoPay',
            'Kopi 20 ribu terus parkir 5 ribu',
            'Makan bakso 15 ribu cash',
            'Ibu transfer 200 ribu ke BCA',
          ]),
          ('Pindah saldo', [
            'Pindah dana dari BCA ke Krom 500 ribu',
            'Tarik tunai 200 ribu dari BCA',
          ]),
          ('Tabungan dan cicilan', [
            'Nabung liburan 500 ribu',
            'Bayar cicilan motor',
          ]),
          ('Utang', [
            'Andi utang ke saya 50 ribu BCA',
            'Aku pinjam ke Budi 100 ribu masuk GoPay',
            'Bayar utang ke Budi 50 ribu pakai BCA',
          ]),
          ('Salah ucap', ['Kopi 20 ribu eh bukan 25 ribu']),
        ]) ...[
          const SizedBox(height: 16),
          Text(title, style: T.label(13, color: C.muted)),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(l, style: T.body(15)),
            ),
        ],
      ]),
    );
