import 'update_card.dart';
import 'goals_ui.dart';
import 'friends_ui.dart';
import 'obligations_ui.dart';
import 'accounts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../services/insights.dart';
import '../state/app_state.dart';
import 'add_sheet.dart';
import 'components.dart';
import 'history_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatelessWidget {
  final void Function(int tab) goTo;
  const HomeScreen({super.key, required this.goTo});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final ins = st.insights;
    final recent = st.recentLimit == 0
        ? st.txns
        : st.txns.take(st.recentLimit).toList();
    final advice = ins.recommendations();
    final hour = DateTime.now().hour;
    final greet = hour < 11
        ? 'Selamat pagi'
        : hour < 15
            ? 'Selamat siang'
            : hour < 19
                ? 'Selamat sore'
                : 'Selamat malam';

    return RefreshIndicator(
      color: C.lime,
      backgroundColor: C.surface,
      onRefresh: () => st.sync(full: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 140),
        children: [
          // Header
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(dayLabel(DateTime.now()), style: T.label(13)),
                const SizedBox(height: 4),
                Text('$greet${st.settings.name.isEmpty ? '' : ', ${st.settings.name}'}',
                    style: T.display(24)),
              ]),
            ),
            if (ins.streak > 0) ...[
              Chip2('${ins.streak}',
                  icon: Icons.local_fire_department_rounded, bg: C.surface2, fg: C.peach),
              const SizedBox(width: 8),
            ],
            Pressable(
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SettingsScreen())),
              child: Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                    color: C.surface2, shape: BoxShape.circle),
                child: Icon(
                  st.syncState == SyncState.syncing ? Icons.sync_rounded : Icons.tune_rounded,
                  size: 20,
                  color: C.text,
                ),
              ),
            ),
          ]),
          const SizedBox(height: 20),
          const UpdateCard(),

          // HERO — kartu lime besar
          _Hero(ins: ins),
          const SizedBox(height: 12),

          // Bento row: ring hari ini + pemasukan/pengeluaran
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                flex: 11,
                child: Bento(
                  onTap: () => goTo(1),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Hari ini', style: T.label(13)),
                    const SizedBox(height: 12),
                    Center(
                      child: Ring(
                        value: ins.todayProgress,
                        size: 112,
                        color: C.lavender,
                        center: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(rpShort(ins.todayExpense), style: T.display(19)),
                          Text(
                              ins.safeDaily > 0
                                  ? 'dari ${rpShort(ins.safeDaily)}'
                                  : 'belum ada batas',
                              style: T.label(10.5)),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Builder(builder: (_) {
                        final (icon, label) =
                            ins.safeDaily == 0 && ins.monthIncome == 0 && ins.s.monthlyBudget == 0
                                ? (Icons.tune_rounded, 'Atur budget')
                                : ins.todayProgress > 1
                                    ? (Icons.warning_amber_rounded, 'Lewat batas')
                                    : ins.todayProgress > 0.8
                                        ? (Icons.hourglass_bottom_rounded, 'Hampir habis')
                                        : (Icons.check_circle_rounded, 'Masih aman');
                        return Chip2(
                        label,
                        icon: icon,
                        bg: ins.todayProgress > 1
                            ? C.coral.withValues(alpha: 0.18)
                            : C.lavender.withValues(alpha: 0.14),
                        fg: ins.todayProgress > 1 ? C.coral : C.lavender,
                      );
                      }),
                    ),
                  ]),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 10,
                child: Column(children: [
                  Expanded(
                    child: _MiniStat(
                      label: 'Pemasukan',
                      value: ins.monthIncome,
                      icon: '↓',
                      color: C.mint,
                      onTap: () => _openHistory(context, TxType.income),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _MiniStat(
                      label: 'Pengeluaran',
                      value: ins.monthExpense,
                      icon: '↑',
                      color: C.coral,
                      onTap: () => _openHistory(context, TxType.expense),
                    ),
                  ),
                ]),
              ),
            ]),
          ),

          SectionTitle('Rekening',
              action: 'Kelola →',
              onAction: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const AccountsScreen()))),
          const AccountsCard(),

          SectionTitle('Cicilan & kewajiban',
              action: st.settings.obligations.isEmpty ? null : 'Semua →',
              onAction: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ObligationsScreen()))),
          const ObligationsCard(),

          Bento(
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const FriendsScreen())),
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const IconTile(Icons.group_rounded, color: C.sky, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Teman & tabungan bersama', style: T.display(15.5)),
                  Text('Tambah teman, saling semangat hemat, nabung bareng.',
                      style: T.body(12.5, color: C.muted)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: C.muted),
            ]),
          ),

          SectionTitle('Target',
              action: st.settings.goals.isEmpty ? null : 'Semua →',
              onAction: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const GoalsScreen()))),
          const GoalsCard(),

          if (!st.widgetInstalled) ...[
            const SizedBox(height: 12),
            Bento(
              gradient: LinearGradient(colors: [
                C.lime.withValues(alpha: 0.18),
                C.surface,
              ]),
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SettingsScreen())),
              child: Row(children: [
                const IconTile(Icons.widgets_rounded, color: C.sky),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Pasang shortcut Dompetku', style: T.display(16)),
                    const SizedBox(height: 2),
                    Text('Catat pemasukan & pengeluaran langsung dari home screen.',
                        style: T.body(12.5, color: C.muted)),
                  ]),
                ),
                const Icon(Icons.chevron_right_rounded, size: 26, color: C.lime),
              ]),
            ),
          ],

          // Rekomendasi teratas
          if (advice.isNotEmpty) ...[
            SectionTitle('Saran untukmu',
                action: 'Semua →', onAction: () => goTo(3)),
            AdviceCard(advice.first, highlight: true),
          ],

          SectionTitle('Transaksi terakhir',
              action: recent.isEmpty ? null : 'Audit →', onAction: () => goTo(1)),
          if (st.txns.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
              child: Row(children: [
                Text('Tampilkan', style: T.label(12)),
                const SizedBox(width: 8),
                for (final n in AppState.recentLimits) ...[
                  GestureDetector(
                    onTap: () => st.setRecentLimit(n),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: st.recentLimit == n ? C.lime : C.surface2,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(n == 0 ? 'Semua' : '$n',
                          style: T.label(12.5,
                              color: st.recentLimit == n ? Colors.black : C.text)),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
              ]),
            ),
          if (recent.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(
                  st.recentLimit == 0
                      ? '${st.txns.length} transaksi · ketuk untuk mengubah atau menghapus'
                      : 'Ketuk transaksi untuk mengubah atau menghapus',
                  style: T.label(11.5, color: C.faint)),
            ),
          Bento(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: recent.isEmpty
                ? const EmptyState(Icons.spa_rounded, 'Belum ada catatan',
                    'Tekan + atau pakai shortcut di home screen.')
                : Column(children: [
                    for (final t in recent)
                      TxTile(t, showDate: !sameDay(t.occurredAt, DateTime.now()),
                          onTap: () => showEditSheet(context, t)),
                  ]),
          ),
        ],
      ),
    );
  }
}

void _openHistory(BuildContext context, TxType type) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => HistoryScreen(type: type)));

class _Hero extends StatelessWidget {
  final Insights ins;
  const _Hero({required this.ins});
  @override
  Widget build(BuildContext context) {
    final negative = ins.spendable < 0;
    final bg = negative ? C.coral : C.lime;
    final cap = ins.s.monthlyBudget > 0 ? ins.s.monthlyBudget : ins.monthIncome;
    final used = cap == 0 ? 0.0 : (ins.monthExpense / cap).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
              color: bg.withValues(alpha: 0.25),
              blurRadius: 40,
              offset: const Offset(0, 14)),
        ],
      ),
      child: Stack(children: [
        // Ornamen lingkaran
        Positioned(
          right: -30,
          top: -40,
          child: Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.black.withValues(alpha: 0.08), width: 22),
            ),
          ),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Sisa uang · ${monthLabel(ins.now)}',
                style: T.label(13, color: Colors.black.withValues(alpha: 0.6))),
          ]),
          const SizedBox(height: 8),
          CountUp(ins.spendable,
              style: T.display(40, color: Colors.black, weight: FontWeight.w700)),
          if (ins.hasAccounts) ...[
            const SizedBox(height: 4),
            Text('Saldo semua rekening + transaksi tanpa rekening',
                style: T.body(12.5, color: Colors.black.withValues(alpha: 0.7))),
          ] else if (cap == 0) ...[
            const SizedBox(height: 6),
            Text('Catat pemasukan, tambah rekening, atau atur budget agar sisa uang terhitung.',
                style: T.body(12.5, color: Colors.black.withValues(alpha: 0.7))),
          ],
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: Stack(children: [
              Container(height: 10, color: Colors.black.withValues(alpha: 0.12)),
              FractionallySizedBox(
                widthFactor: used,
                child: Container(height: 10, color: Colors.black),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Text('Terpakai ${pct(used)}',
                style: T.label(12, color: Colors.black.withValues(alpha: 0.7))),
            const Spacer(),
            Text('${ins.daysLeft} hari lagi',
                style: T.label(12, color: Colors.black.withValues(alpha: 0.7))),
          ]),
        ]),
      ]),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label, icon;
  final int value;
  final Color color;
  final VoidCallback onTap;
  const _MiniStat(
      {required this.label,
      required this.value,
      required this.icon,
      required this.color,
      required this.onTap});
  @override
  Widget build(BuildContext context) => Bento(
        onTap: onTap,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.18), shape: BoxShape.circle),
                child: Text(icon, style: T.display(15, color: color)),
              ),
              const SizedBox(width: 8),
              Text(label, style: T.label(12)),
            ]),
            const SizedBox(height: 10),
            FittedBox(
                child: CountUp(value, style: T.display(20), format: rpShort)),
          ],
        ),
      );
}

class AdviceCard extends StatelessWidget {
  final Advice a;
  final bool highlight;
  const AdviceCard(this.a, {super.key, this.highlight = false});

  Color get toneColor => switch (a.tone) {
        Tone.good => C.mint,
        Tone.info => C.sky,
        Tone.warn => C.peach,
        Tone.bad => C.coral,
      };

  @override
  Widget build(BuildContext context) => Bento(
        gradient: highlight
            ? LinearGradient(
                colors: [toneColor.withValues(alpha: 0.22), C.surface],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight)
            : null,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: toneColor.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(16)),
            child: Icon(AppIcons.of(a.icon), size: 24, color: toneColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.title, style: T.display(16.5, weight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(a.body, style: T.body(13.5, color: C.muted)),
            ]),
          ),
        ]),
      );
}
