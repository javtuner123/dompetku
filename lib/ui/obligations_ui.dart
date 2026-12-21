import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/goals.dart' show durationLabel;
import '../data/obligations.dart';
import '../state/app_state.dart';
import 'accounts.dart' show RupiahFormatter, dotsRp;
import 'components.dart';

String _monthYear(DateTime d) => DateFormat('MMMM yyyy', 'id_ID').format(d);
String _shortDate(DateTime d) => DateFormat('d MMM yyyy', 'id_ID').format(d);

/// Label & warna status pembayaran berikutnya.
(String, Color) _stateLabel(ObligationStatus s) {
  final d = s.nextDue;
  if (s.finished) return ('Lunas', C.mint);
  if (d == null) return ('Tidak ada jadwal', C.muted);
  final n = s.daysLeft;
  switch (s.state) {
    case DueState.overdue:
      return ('Terlambat ${-n} hari', C.coral);
    case DueState.dueSoon:
      return (
        n == 0 ? 'Jatuh tempo hari ini' : (n == 1 ? 'Besok' : '$n hari lagi'),
        C.peach,
      );
    case DueState.paid:
      return ('Bulan ini lunas', C.mint);
    case DueState.upcoming:
    case DueState.none:
      return ('$n hari lagi', C.lime);
  }
}

/// Ringkasan di Beranda.
class ObligationsCard extends StatelessWidget {
  const ObligationsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final sum = st.obligations;
    if (sum.items.isEmpty) {
      return Bento(
        onTap: () => showObligationEditor(context),
        child: Row(
          children: [
            const IconTile(Icons.event_repeat_rounded, color: C.lavender),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Catat cicilan', style: T.display(16)),
                  const SizedBox(height: 2),
                  Text(
                    'Kredit motor, KPR, paylater, kos, langganan: diingatkan '
                    'sebelum jatuh tempo & disisihkan dari batas aman.',
                    style: T.body(12.5, color: C.muted),
                  ),
                ],
              ),
            ),
            const Icon(Icons.add_rounded, size: 26, color: C.lavender),
          ],
        ),
      );
    }

    final total = sum.monthTotal;
    final paid = sum.monthPaid;
    final next = [...sum.active]
      ..removeWhere((s) => s.nextDue == null)
      ..sort((a, b) => a.nextDue!.compareTo(b.nextDue!));

    return Bento(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ObligationsScreen()),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Bulan ini', style: T.label(12.5)),
                    const SizedBox(height: 2),
                    Text(
                      total == 0
                          ? 'Tidak ada tagihan'
                          : '${rpShort(paid)} dari ${rpShort(total)}',
                      style: T.display(20),
                    ),
                  ],
                ),
              ),
              if (sum.monthUnpaid > 0)
                Chip2(
                  'Sisa ${rpShort(sum.monthUnpaid)}',
                  bg: C.lavender.withValues(alpha: 0.18),
                  fg: C.lavender,
                ),
            ],
          ),
          if (total > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: (paid / total).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: C.surface2,
                color: C.lavender,
              ),
            ),
          ],
          for (final s in next.take(3)) ...[
            const SizedBox(height: 12),
            _DueRow(s),
          ],
        ],
      ),
    );
  }
}

/// Satu baris: ikon, nama, tanggal, tombol Bayar.
class _DueRow extends StatelessWidget {
  final ObligationStatus s;
  const _DueRow(this.s);

  @override
  Widget build(BuildContext context) {
    final (label, color) = _stateLabel(s);
    final canPay = s.state != DueState.paid && !s.finished;
    return Row(
      children: [
        IconTile(AppIcons.of(s.o.kind.icon), color: color, size: 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.o.name,
                style: T.body(14.5, weight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                '${rpShort(s.o.amount)} · $label',
                style: T.body(12.5, color: color),
              ),
            ],
          ),
        ),
        if (canPay)
          TextButton(
            onPressed: () => showPaySheet(context, s),
            style: TextButton.styleFrom(foregroundColor: C.lime),
            child: const Text('Bayar'),
          ),
      ],
    );
  }
}

/// Semua cicilan & kewajiban.
class ObligationsScreen extends StatelessWidget {
  const ObligationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final sum = st.obligations;
    final items = [...sum.items]
      ..sort((a, b) {
        if (a.finished != b.finished) return a.finished ? 1 : -1;
        final x = a.nextDue, y = b.nextDue;
        if (x == null || y == null) return x == null ? 1 : -1;
        return x.compareTo(y);
      });
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: C.surface2,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                      color: C.text,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(child: Text('Cicilan & kewajiban', style: T.display(24))),
              ],
            ),
            const SizedBox(height: 18),
            if (items.isNotEmpty) ...[
              Bento(
                child: Row(
                  children: [
                    Expanded(
                      child: _Stat(
                        'Tagihan bulan ini',
                        rpShort(sum.monthTotal),
                        C.text,
                      ),
                    ),
                    Expanded(
                      child: _Stat(
                        'Belum dibayar',
                        rpShort(sum.monthUnpaid),
                        sum.monthUnpaid > 0 ? C.peach : C.mint,
                      ),
                    ),
                    Expanded(
                      child: _Stat(
                        'Sisa utang',
                        rpShort(sum.remainingDebt),
                        C.lavender,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            for (final s in items) ...[
              _ObligationTile(s),
              const SizedBox(height: 10),
            ],
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: EmptyState(
                  Icons.event_repeat_rounded,
                  'Belum ada cicilan',
                  'Tambahkan kredit, pinjaman, paylater, sewa, atau langganan '
                      'supaya diingatkan sebelum jatuh tempo.',
                ),
              ),
            const SizedBox(height: 6),
            SizedBox(
              height: 56,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: C.lime,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                onPressed: st.settings.obligations.length >= Obligation.maxItems
                    ? null
                    : () => showObligationEditor(context),
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  'Tambah cicilan / kewajiban',
                  style: T.display(16, color: Colors.black),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Tagihan bulan ini otomatis disisihkan dari batas aman harian. '
              'Pembayaran dicatat sebagai pengeluaran (kategori Tagihan), jadi '
              'saldo rekening ikut berkurang. Salah tandai? Hapus transaksinya '
              'di Riwayat.',
              style: T.body(13, color: C.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label, value;
  final Color color;
  const _Stat(this.label, this.value, this.color);
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: T.label(11.5)),
      const SizedBox(height: 4),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(value, style: T.display(17, color: color)),
      ),
    ],
  );
}

class _ObligationTile extends StatelessWidget {
  final ObligationStatus s;
  const _ObligationTile(this.s);

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final o = s.o;
    final (label, color) = _stateLabel(s);
    final acc = st.accountById(o.accountId);
    final lines = <(IconData, String)>[
      if (s.nextDue != null && !s.finished)
        (
          Icons.event_rounded,
          'Berikutnya ${_shortDate(s.nextDue!)}'
              '${s.nextNumber != null && o.tenor > 0 ? ' · ke-${s.nextNumber} dari ${o.tenor}' : ''}',
        ),
      if (s.payoffMonth != null)
        (
          Icons.flag_rounded,
          'Lunas ${_monthYear(s.payoffMonth!)} · sisa ${rp(s.remainingAmount!)}'
              ' (${durationLabel(s.remainingCount!)})',
        ),
      if (o.tenor == 0)
        (Icons.all_inclusive_rounded, 'Rutin tanpa akhir, tiap tgl ${o.dueDay}'),
      if (acc != null) (Icons.account_balance_wallet_rounded, 'Dari ${acc.name}'),
      if (o.autoPay)
        (Icons.bolt_rounded, 'Autodebet: dicatat otomatis di tanggal jatuh tempo'),
    ];

    return Bento(
      onTap: () => showObligationEditor(context, obligation: o),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(AppIcons.of(o.kind.icon), color: color, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      o.name,
                      style: T.display(17),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${rp(o.amount)}/bulan · ${o.kind.label}',
                      style: T.label(12.5),
                    ),
                  ],
                ),
              ),
              Chip2(label, bg: color.withValues(alpha: 0.16), fg: color),
            ],
          ),
          if (o.tenor > 0) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: s.progress,
                minHeight: 8,
                backgroundColor: C.surface2,
                color: s.finished ? C.mint : C.lavender,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Sudah dibayar ${s.paidCount} dari ${o.tenor} kali',
              style: T.label(12),
            ),
          ],
          const SizedBox(height: 6),
          for (final (icon, text) in lines)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: IconLabel(icon, text, style: T.body(13, color: C.muted)),
            ),
          if (s.state != DueState.paid && !s.finished && s.nextMonth != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: s.state == DueState.overdue ? C.coral : C.lime,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () => showPaySheet(context, s),
                icon: const Icon(Icons.check_rounded, size: 20),
                label: Text(
                  'Tandai sudah dibayar',
                  style: T.label(14, color: Colors.black),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Form bayar

Future<void> showPaySheet(BuildContext context, ObligationStatus s) =>
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => _PaySheet(s),
    );

class _PaySheet extends StatefulWidget {
  final ObligationStatus s;
  const _PaySheet(this.s);
  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  late final Obligation o = widget.s.o;
  late final DateTime month = widget.s.nextMonth!;
  late final amount = TextEditingController(text: dotsRp(o.amount));
  late String? accountId = o.accountId;
  DateTime at = DateTime.now();
  String? error;
  bool busy = false;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: at,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
      builder: (c, child) => Theme(
        data: Theme.of(c).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: C.lime,
            onPrimary: Colors.black,
            surface: C.surface,
          ),
        ),
        child: child!,
      ),
    );
    if (d != null) setState(() => at = DateTime(d.year, d.month, d.day, 12));
  }

  Future<void> _save() async {
    final v = int.tryParse(amount.text.replaceAll(RegExp(r'[^0-9]'), ''));
    if (v == null || v <= 0 || v > Obligation.maxAmount) {
      return setState(() => error = 'Isi nominal yang dibayar');
    }
    setState(() => busy = true);
    final st = context.read<AppState>();
    final paidAt = DateUtils.isSameDay(at, DateTime.now()) ? DateTime.now() : at;
    await st.payObligation(o, month, amount: v, at: paidAt, accountId: accountId);
    HapticFeedback.lightImpact();
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${o.name}: tercatat sudah dibayar')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final n = o.numberOf(month);
    return _Sheet(
      title: 'Bayar ${o.name}',
      children: [
        Text(
          'Tagihan ${_monthYear(month)}'
          '${n != null && o.tenor > 0 ? ' · ke-$n dari ${o.tenor}' : ''}'
          ' · jatuh tempo ${_shortDate(o.dueDate(month))}',
          style: T.body(13.5, color: C.muted),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: amount,
          keyboardType: TextInputType.number,
          inputFormatters: [RupiahFormatter()],
          style: T.display(22),
          decoration: const InputDecoration(
            prefixText: 'Rp ',
            helperText: 'Ubah bila nominal bulan ini berbeda (denda, bunga, dll.)',
          ),
        ),
        const SizedBox(height: 14),
        if (st.accounts.isNotEmpty) ...[
          Text('Dibayar dari', style: T.label(12.5)),
          const SizedBox(height: 8),
          _AccountChips(
            selected: accountId,
            onChanged: (id) => setState(() => accountId = id),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: Text(
                'Tanggal bayar: ${_shortDate(at)}',
                style: T.body(14.5),
              ),
            ),
            TextButton(onPressed: _pickDate, child: const Text('Ubah')),
          ],
        ),
        if (error != null) Text(error!, style: T.body(13, color: C.coral)),
        const SizedBox(height: 12),
        _PrimaryButton('Tandai sudah dibayar', busy ? null : _save),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Form tambah / ubah

Future<void> showObligationEditor(BuildContext context, {Obligation? obligation}) =>
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => _EditorSheet(obligation),
    );

class _EditorSheet extends StatefulWidget {
  final Obligation? o;
  const _EditorSheet(this.o);
  @override
  State<_EditorSheet> createState() => _EditorSheetState();
}

class _EditorSheetState extends State<_EditorSheet> {
  late final Obligation? old = widget.o;
  late ObligationKind kind = old?.kind ?? ObligationKind.cicilan;
  late final name = TextEditingController(text: old?.name ?? '');
  late final amount = TextEditingController(
    text: old == null ? '' : dotsRp(old!.amount),
  );
  late final day = TextEditingController(text: old?.dueDay.toString() ?? '');
  late bool hasEnd = old == null
      ? !_ongoingKinds.contains(kind)
      : old!.tenor > 0;
  late final tenor = TextEditingController(
    text: (old?.tenor ?? 0) == 0 ? '' : old!.tenor.toString(),
  );
  late final paid = TextEditingController(
    text: (old?.paidBefore ?? 0) == 0 ? '' : old!.paidBefore.toString(),
  );
  late String? accountId = old?.accountId;
  late bool autoPay = old?.autoPay ?? false;
  late bool remind = old?.remind ?? true;
  String? error;

  static const _ongoingKinds = {
    ObligationKind.sewa,
    ObligationKind.langganan,
    ObligationKind.asuransi,
    ObligationKind.kartu,
  };

  @override
  void dispose() {
    for (final c in [name, amount, day, tenor, paid]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _int(TextEditingController c) {
    final d = c.text.replaceAll(RegExp(r'[^0-9]'), '');
    return d.isEmpty ? null : int.tryParse(d);
  }

  /// Hasil isian saat ini, atau pesan kesalahan.
  (Obligation?, String?) _read() {
    final n = name.text.trim();
    final a = _int(amount);
    final d = _int(day);
    final t = hasEnd ? _int(tenor) : 0;
    final p = hasEnd ? (_int(paid) ?? 0) : 0;
    if (n.isEmpty) return (null, 'Isi nama, mis. Kredit motor');
    if (a == null || a <= 0 || a > Obligation.maxAmount) {
      return (null, 'Isi nominal per bulan');
    }
    if (d == null || d < 1 || d > 31) return (null, 'Tanggal jatuh tempo 1–31');
    if (t == null || t < 0 || t > Obligation.maxTenor) {
      return (null, 'Isi lama cicilan (jumlah bulan), maks. ${Obligation.maxTenor}');
    }
    if (hasEnd && t == 0) return (null, 'Isi lama cicilan (jumlah bulan)');
    if (p > t) return (null, 'Sudah dibayar tidak boleh lebih dari $t kali');
    final base =
        old ??
        Obligation(
          id: const Uuid().v4(),
          name: n,
          amount: a,
          dueDay: d,
          start: ObligationStatus.firstMonth(d, DateTime.now()),
        );
    return (
      base.copyWith(
        name: n,
        kind: kind,
        amount: a,
        dueDay: d,
        tenor: t,
        paidBefore: p,
        accountId: accountId,
        autoPay: autoPay,
        remind: remind,
      ),
      null,
    );
  }

  Future<void> _save() async {
    final (o, err) = _read();
    if (o == null) return setState(() => error = err);
    final st = context.read<AppState>();
    if (old == null && st.settings.obligations.length >= Obligation.maxItems) {
      return setState(() => error = 'Maksimal ${Obligation.maxItems} kewajiban');
    }
    await st.saveObligation(o);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final st = context.read<AppState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: C.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text('Hapus ${old!.name}?', style: T.display(20)),
        content: Text(
          'Pembayaran yang sudah dicatat tetap ada di Riwayat.',
          style: T.body(14.5, color: C.muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: C.coral,
              foregroundColor: Colors.black,
            ),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await st.deleteObligation(old!);
    if (mounted) Navigator.pop(context);
  }

  /// "Pembayaran berikutnya 25 Des 2026 (ke-7 dari 24) · lunas Nov 2028".
  String? _preview(AppState st) {
    final (o, _) = _read();
    if (o == null) return null;
    final s = ObligationStatus(o, st.txns.map((t) => t.id).toSet());
    if (s.finished) return 'Sudah lunas.';
    final next = s.nextDue;
    if (next == null) return null;
    final num = s.nextNumber;
    final parts = [
      'Pembayaran berikutnya ${_shortDate(next)}'
          '${num != null && o.tenor > 0 ? ' (ke-$num dari ${o.tenor})' : ''}',
      if (s.payoffMonth != null)
        'lunas ${_monthYear(s.payoffMonth!)}, sisa ${rp(s.remainingAmount!)}',
    ];
    return '${parts.join(' · ')}.';
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    InputDecoration deco(String hint, {String? prefix, String? suffix}) =>
        InputDecoration(
          hintText: hint,
          prefixText: prefix,
          suffixText: suffix,
          counterText: '',
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        );
    final preview = _preview(st);

    return _Sheet(
      title: old == null ? 'Cicilan / kewajiban baru' : 'Ubah ${old!.name}',
      onDelete: old == null ? null : _delete,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final k in ObligationKind.values)
              _Choice(
                k.label,
                kind == k,
                () => setState(() {
                  kind = k;
                  if (old == null) hasEnd = !_ongoingKinds.contains(k);
                }),
                AppIcons.of(k.icon),
              ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: name,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          style: T.body(16),
          onChanged: (_) => setState(() {}),
          decoration: deco('Nama, mis. Kredit motor Adira'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahFormatter()],
                style: T.body(16),
                onChanged: (_) => setState(() {}),
                decoration: deco('Per bulan', prefix: 'Rp '),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: TextField(
                controller: day,
                keyboardType: TextInputType.number,
                maxLength: 2,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: T.body(16),
                onChanged: (_) => setState(() {}),
                decoration: deco('Tgl', prefix: 'Tgl '),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          children: [
            _Choice('Ada akhirnya (tenor)', hasEnd, () => setState(() => hasEnd = true)),
            _Choice('Rutin tanpa akhir', !hasEnd, () => setState(() => hasEnd = false)),
          ],
        ),
        if (hasEnd) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: tenor,
                  keyboardType: TextInputType.number,
                  maxLength: 3,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: T.body(16),
                  onChanged: (_) => setState(() {}),
                  decoration: deco('Lama cicilan', suffix: 'bulan'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: paid,
                  keyboardType: TextInputType.number,
                  maxLength: 3,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: T.body(16),
                  onChanged: (_) => setState(() {}),
                  decoration: deco('Sudah dibayar', suffix: 'kali'),
                ),
              ),
            ],
          ),
        ],
        if (st.accounts.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Dibayar dari', style: T.label(12.5)),
          const SizedBox(height: 8),
          _AccountChips(
            selected: accountId,
            onChanged: (id) => setState(() => accountId = id),
          ),
        ],
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: autoPay,
          onChanged: (v) => setState(() => autoPay = v),
          activeThumbColor: C.lime,
          title: Text('Autodebet', style: T.body(15, weight: FontWeight.w600)),
          subtitle: Text(
            'Dicatat otomatis sebagai sudah dibayar di tanggal jatuh tempo.',
            style: T.body(12.5, color: C.muted),
          ),
        ),
        if (!autoPay)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: remind,
            onChanged: (v) => setState(() => remind = v),
            activeThumbColor: C.lime,
            title: Text('Ingatkan', style: T.body(15, weight: FontWeight.w600)),
            subtitle: Text(
              'Notifikasi H-1 dan di hari jatuh tempo bila belum ditandai dibayar '
              '(tanpa menampilkan nominal).',
              style: T.body(12.5, color: C.muted),
            ),
          ),
        if (preview != null) ...[
          const SizedBox(height: 6),
          IconLabel(
            Icons.event_available_rounded,
            preview,
            style: T.body(13, color: C.lavender),
          ),
        ],
        if (old == null && hasEnd) ...[
          const SizedBox(height: 6),
          Text(
            'Kalau tanggal jatuh tempo bulan ini sudah lewat, bulan ini dianggap '
            'sudah dibayar: masukkan ke "Sudah dibayar".',
            style: T.body(12, color: C.muted),
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error!, style: T.body(13, color: C.coral)),
        ],
        const SizedBox(height: 14),
        _PrimaryButton('Simpan', _save),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Komponen kecil

class _Sheet extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final VoidCallback? onDelete;
  const _Sheet({required this.title, required this.children, this.onDelete});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
    child: Container(
      decoration: const BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: C.faint,
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: T.display(22),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onDelete != null)
                    IconButton(
                      onPressed: onDelete,
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: C.coral,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}

class _Choice extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  const _Choice(this.label, this.selected, this.onTap, [this.icon]);

  @override
  Widget build(BuildContext context) {
    final style = T.label(13, color: selected ? Colors.black : C.text);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? C.lime : C.surface2,
          borderRadius: BorderRadius.circular(99),
        ),
        child: icon == null
            ? Text(label, style: style)
            : IconLabel(icon!, label, style: style),
      ),
    );
  }
}

class _AccountChips extends StatelessWidget {
  final String? selected;
  final ValueChanged<String?> onChanged;
  const _AccountChips({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _Choice('Tidak ditentukan', selected == null, () => onChanged(null)),
        for (final a in st.accounts)
          _Choice(
            a.name,
            selected == a.id,
            () => onChanged(a.id),
            AppIcons.of(a.icon),
          ),
      ],
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const _PrimaryButton(this.label, this.onPressed);

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 56,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: C.lime,
        foregroundColor: Colors.black,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      onPressed: onPressed,
      child: Text(label, style: T.display(17, color: Colors.black)),
    ),
  );
}
