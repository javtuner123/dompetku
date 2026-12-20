import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/goals.dart';
import '../state/app_state.dart';
import 'accounts.dart' show RupiahFormatter, dotsRp;
import 'components.dart';

String _monthYear(DateTime d) => DateFormat('MMMM yyyy', 'id_ID').format(d);

/// Ringkasan target di Beranda.
class GoalsCard extends StatelessWidget {
  const GoalsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final goals = st.settings.goals;
    if (goals.isEmpty) {
      return Bento(
        onTap: () => showGoalEditor(context),
        child: Row(
          children: [
            const IconTile(Icons.flag_rounded, color: C.lime),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Buat target', style: T.display(16)),
                  const SizedBox(height: 2),
                  Text(
                    'Mis. beli rumah: lihat butuh berapa lama dengan kebiasaan menabungmu.',
                    style: T.body(12.5, color: C.muted),
                  ),
                ],
              ),
            ),
            const Icon(Icons.add_rounded, size: 26, color: C.lime),
          ],
        ),
      );
    }
    return Column(
      children: [
        for (final g in goals.take(2)) ...[
          _GoalTile(goal: g, compact: true),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _GoalTile extends StatelessWidget {
  final Goal goal;
  final bool compact;
  const _GoalTile({required this.goal, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final plan = st.planFor(goal);
    String money(int v) => rpShort(v);
    final acc = st.accountById(goal.accountId);

    final String headline;
    final Color tone;
    if (plan.done) {
      headline = 'Tercapai!';
      tone = C.mint;
    } else if (plan.monthsNeeded == null) {
      headline = 'Belum ada sisa uang tiap bulan';
      tone = C.coral;
    } else {
      headline = '± ${durationLabel(plan.monthsNeeded!)} lagi';
      tone = plan.onTrack == false ? C.peach : C.lime;
    }

    return Bento(
      onTap: () => compact
          ? Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const GoalsScreen()))
          : showGoalEditor(context, goal: goal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(AppIcons.of(goal.icon), color: tone, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goal.name,
                      style: T.display(17),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${money(plan.saved)} dari ${money(plan.target)}',
                      style: T.label(12.5),
                    ),
                  ],
                ),
              ),
              Text(
                '${(plan.progress * 100).floor()}%',
                style: T.display(18, color: tone),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: plan.progress,
              minHeight: 8,
              backgroundColor: C.surface2,
              color: tone,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            headline,
            style: T.body(14.5, weight: FontWeight.w600, color: tone),
          ),
          if (!compact) ...[
            const SizedBox(height: 6),
            ..._details(plan, acc?.name, money),
          ] else if (plan.eta != null && !plan.done)
            Text(
              'Perkiraan tercapai ${_monthYear(plan.eta!)}',
              style: T.label(12),
            ),
        ],
      ),
    );
  }

  List<Widget> _details(
    GoalPlan p,
    String? accName,
    String Function(int) money,
  ) {
    final lines = <(IconData?, String)>[];
    final basis = p.basisMonths == 0
        ? 'bulan ini (data masih sedikit)'
        : 'rata-rata ${p.basisMonths} bulan terakhir';
    if (p.monthlySaving > 0) {
      lines.add((
        null,
        'Kebiasaan menabungmu: ${money(p.monthlySaving)}/bulan ($basis).',
      ));
    } else {
      lines.add((
        null,
        'Pengeluaranmu ≥ pemasukan ($basis), jadi target belum bisa diperkirakan.',
      ));
    }
    if (!p.done && p.eta != null) {
      lines.add((
        null,
        'Perkiraan tercapai ${_monthYear(p.eta!)}, kalau seluruh sisa uang '
            'bulanan dialokasikan ke target ini.',
      ));
    }
    if (p.deadline != null && !p.done) {
      final req = p.requiredPerMonth!;
      lines.add(
        p.onTrack == true
            ? (
                Icons.check_circle_rounded,
                'Aman untuk tenggat ${_monthYear(p.deadline!)} (butuh ${money(req)}/bulan).',
              )
            : (
                Icons.warning_amber_rounded,
                'Agar tercapai ${_monthYear(p.deadline!)}, perlu menabung '
                    '${money(req)}/bulan, kurang ${money(req - p.monthlySaving.clamp(0, req))}/bulan '
                    'dari kebiasaanmu sekarang.',
              ),
      );
    } else if (!p.done) {
      // Simulasi: kalau menabung lebih banyak.
      final faster = p.monthlySaving > 0 ? (p.monthlySaving * 1.2).round() : 0;
      if (faster > 0) {
        final m = (p.remaining / faster).ceil();
        lines.add((
          Icons.lightbulb_rounded,
          'Tambah 20% (${money(faster)}/bulan) → ${durationLabel(m)}.',
        ));
      }
    }
    lines.add((
      Icons.account_balance_wallet_rounded,
      accName != null ? 'Dana diambil dari saldo kantong "$accName".' : 'Dana terkumpul diisi manual. Tautkan ke kantong agar terhitung otomatis.',
    ));
    return [
      for (final (icon, text) in lines)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (icon != null) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(icon, size: 15, color: C.muted),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(text, style: T.body(13, color: C.muted)),
              ),
            ],
          ),
        ),
    ];
  }
}

/// Semua target.
class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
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
                    child: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: C.text),
                  ),
                ),
                const SizedBox(width: 14),
                Text('Target', style: T.display(26)),
              ],
            ),
            const SizedBox(height: 18),
            for (final g in st.settings.goals) ...[
              _GoalTile(goal: g),
              const SizedBox(height: 10),
            ],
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
                onPressed: () => showGoalEditor(context),
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  'Tambah target',
                  style: T.display(16, color: Colors.black),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Perkiraan dihitung dari rata-rata sisa uang (pemasukan − pengeluaran) '
              'per bulan di 3 bulan terakhir. Makin rajin mencatat, makin akurat.',
              style: T.body(13, color: C.muted),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

Future<void> showGoalEditor(BuildContext context, {Goal? goal}) =>
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (_) => _GoalSheet(goal: goal),
    );

class _GoalSheet extends StatefulWidget {
  final Goal? goal;
  const _GoalSheet({this.goal});
  @override
  State<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends State<_GoalSheet> {
  late final name = TextEditingController(text: widget.goal?.name ?? '');
  late final target = TextEditingController(
    text: widget.goal == null ? '' : dotsRp(widget.goal!.target),
  );
  late final saved = TextEditingController(
    text: (widget.goal?.saved ?? 0) == 0 ? '' : dotsRp(widget.goal!.saved),
  );
  late String icon = widget.goal?.icon ?? AppIcons.goalKeys.first;
  late String? accountId = widget.goal?.accountId;
  late DateTime? deadline = widget.goal?.deadline;
  String? error;

  @override
  void dispose() {
    name.dispose();
    target.dispose();
    saved.dispose();
    super.dispose();
  }

  int? _num(TextEditingController c) {
    final d = c.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.isEmpty) return 0;
    final v = int.tryParse(d);
    return v == null || v > Goal.maxAmount ? null : v;
  }

  Future<void> _save() async {
    final n = name.text.trim();
    final t = _num(target);
    final s = _num(saved);
    if (n.isEmpty) {
      return setState(() => error = 'Isi nama target, mis. Beli rumah');
    }
    if (t == null || t <= 0) return setState(() => error = 'Isi jumlah target');
    if (s == null) return setState(() => error = 'Dana terkumpul tidak valid');
    final st = context.read<AppState>();
    if (widget.goal == null && st.settings.goals.length >= Goal.maxGoals) {
      return setState(() => error = 'Maksimal ${Goal.maxGoals} target');
    }
    final g = (widget.goal ?? Goal(id: const Uuid().v4(), name: n, target: t))
        .copyWith(
          name: n,
          icon: icon,
          target: t,
          saved: s,
          accountId: accountId,
          deadline: deadline,
        );
    await st.saveGoal(g);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final st = context.read<AppState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: C.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text('Hapus target?', style: T.display(20)),
        content: Text(
          'Saldo kantong dan transaksi tidak ikut terhapus.',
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
    await st.deleteGoal(widget.goal!);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: deadline ?? DateTime(now.year + 1, now.month, now.day),
      firstDate: DateTime(now.year, now.month, now.day + 1),
      lastDate: DateTime(now.year + 50),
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
    if (d != null) setState(() => deadline = d);
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    Widget chip(String label, bool sel, VoidCallback onTap, [IconData? ic]) =>
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: sel ? C.lime : C.surface2,
              borderRadius: BorderRadius.circular(99),
            ),
            child: ic == null
                ? Text(
                    label,
                    style: T.label(13, color: sel ? Colors.black : C.text),
                  )
                : IconLabel(
                    ic,
                    label,
                    style: T.label(13, color: sel ? Colors.black : C.text),
                  ),
          ),
        );
    InputDecoration deco(String hint, {String? prefix}) => InputDecoration(
      hintText: hint,
      prefixText: prefix,
      counterText: '',
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    );

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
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
                        widget.goal == null ? 'Target baru' : 'Ubah target',
                        style: T.display(22),
                      ),
                    ),
                    if (widget.goal != null)
                      IconButton(
                        onPressed: _delete,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: C.coral,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 46,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: AppIcons.goalKeys.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final e = AppIcons.goalKeys[i];
                      return GestureDetector(
                        onTap: () => setState(() => icon = e),
                        child: Container(
                          width: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: e == icon ? C.lime : C.surface2,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(
                            AppIcons.of(e),
                            size: 22,
                            color: e == icon ? Colors.black : C.text,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: name,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.sentences,
                  style: T.body(16),
                  decoration: deco('Nama, mis. Beli rumah'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: target,
                  keyboardType: TextInputType.number,
                  inputFormatters: [RupiahFormatter()],
                  style: T.body(16),
                  decoration: deco('Jumlah target', prefix: 'Rp '),
                ),
                const SizedBox(height: 16),
                Text('Dana terkumpul diambil dari', style: T.label(12.5)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    chip(
                      'Isi manual',
                      accountId == null,
                      () => setState(() => accountId = null),
                      Icons.edit_rounded,
                    ),
                    for (final a in st.accounts)
                      chip(
                        a.name,
                        accountId == a.id,
                        () => setState(() => accountId = a.id),
                        AppIcons.of(a.icon),
                      ),
                  ],
                ),
                if (accountId == null) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: saved,
                    keyboardType: TextInputType.number,
                    inputFormatters: [RupiahFormatter()],
                    style: T.body(16),
                    decoration: deco(
                      'Sudah terkumpul (opsional)',
                      prefix: 'Rp ',
                    ),
                  ),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Saldo kantong ini otomatis dihitung sebagai dana terkumpul. '
                      'Tip: buat kantong khusus, mis. "Tabungan rumah".',
                      style: T.body(12.5, color: C.muted),
                    ),
                  ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        deadline == null
                            ? 'Tanpa tenggat'
                            : 'Tenggat: ${_monthYear(deadline!)}',
                        style: T.body(14.5),
                      ),
                    ),
                    if (deadline != null)
                      TextButton(
                        onPressed: () => setState(() => deadline = null),
                        child: const Text('Hapus'),
                      ),
                    TextButton(
                      onPressed: _pickDeadline,
                      child: Text(deadline == null ? 'Atur tenggat' : 'Ubah'),
                    ),
                  ],
                ),
                if (error != null) ...[
                  const SizedBox(height: 4),
                  Text(error!, style: T.body(13, color: C.coral)),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: C.lime,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    onPressed: _save,
                    child: Text(
                      'Simpan target',
                      style: T.display(17, color: Colors.black),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
