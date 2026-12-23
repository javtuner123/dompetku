import 'update_card.dart';
import 'goals_ui.dart';
import 'debts_ui.dart';
import 'friends_ui.dart';
import 'obligations_ui.dart';
import 'accounts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/debts.dart';
import '../data/models.dart';
import '../services/insights.dart';
import '../state/app_state.dart';
import 'add_sheet.dart';
import 'components.dart';
import 'history_screen.dart';
import 'search_screen.dart';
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
      color: C.accent,
      backgroundColor: C.surface,
      onRefresh: () => st.sync(full: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          // Header
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(dayLabel(DateTime.now()), style: T.label(13)),
                const SizedBox(height: 4),
                Text('$greet${st.settings.name.isEmpty ? '' : ', ${st.settings.name}'}',
                    style: T.display(22)),
              ]),
            ),
            IconButton(
              tooltip: 'Pengaturan',
              onPressed: () => _open(context, const SettingsScreen()),
              icon: Icon(
                st.syncState == SyncState.syncing
                    ? Icons.sync_rounded
                    : Icons.settings_rounded,
                color: C.muted,
              ),
            ),
          ]),
          const SizedBox(height: 22),
          const UpdateCard(),
          _Money(ins: ins),
          const SizedBox(height: 12),
          _Today(ins: ins, onTap: () => goTo(1)),

          if (st.obligations.attention.isNotEmpty) ...[
            const SectionTitle('Perlu dibayar'),
            Bento(
              padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
              child: Column(children: [
                for (final s in st.obligations.attention.take(3))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: DueRow(s),
                  ),
              ]),
            ),
          ],

          SectionTitle('Rekening',
              action: 'Kelola',
              onAction: () => _open(context, const AccountsScreen())),
          const AccountsCard(),

          const SectionTitle('Rencana & kewajiban'),
          const _Plans(),

          if (!st.widgetInstalled) ...[
            const SizedBox(height: 12),
            Bento(
              onTap: () => _open(context, const SettingsScreen()),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Catat tanpa membuka aplikasi',
                        style: T.body(15, weight: FontWeight.w600)),
                    Text('Pasang shortcut Dompetku di layar depan HP.',
                        style: T.body(13.5, color: C.muted)),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: C.faint),
              ]),
            ),
          ],

          // Rekomendasi teratas
          if (advice.isNotEmpty) ...[
            SectionTitle('Saran untukmu',
                action: 'Semua', onAction: () => goTo(3)),
            AdviceCard(advice.first),
          ],

          Padding(
            padding: const EdgeInsets.only(top: 22, bottom: 4),
            child: Row(children: [
              Expanded(child: Text('Transaksi terakhir', style: T.display(17))),
              if (st.txns.isNotEmpty)
                PopupMenuButton<int>(
                  tooltip: 'Jumlah yang ditampilkan',
                  initialValue: st.recentLimit,
                  onSelected: st.setRecentLimit,
                  itemBuilder: (_) => [
                    for (final n in AppState.recentLimits)
                      PopupMenuItem(
                          value: n,
                          child: Text(n == 0 ? 'Semua transaksi' : '$n terakhir')),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    child: Row(children: [
                      Text(st.recentLimit == 0 ? 'Semua' : '${st.recentLimit} terakhir',
                          style: T.body(14, weight: FontWeight.w600, color: C.accent)),
                      Icon(Icons.expand_more_rounded, size: 20, color: C.accent),
                    ]),
                  ),
                ),
            ]),
          ),
          if (recent.isNotEmpty) ...[
            const SearchBox(),
            const SizedBox(height: 12),
          ],
          Bento(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: recent.isEmpty
                ? const EmptyState(Icons.spa_rounded, 'Belum ada catatan',
                    'Tekan tombol + di bawah untuk mulai.')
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

void _open(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

/// Angka terpenting: sisa uang, lalu masuk & keluar bulan ini.
class _Money extends StatelessWidget {
  final Insights ins;
  const _Money({required this.ins});

  @override
  Widget build(BuildContext context) {
    final cap = ins.s.monthlyBudget > 0 ? ins.s.monthlyBudget : ins.monthIncome;
    final used = cap == 0 ? 0.0 : ins.monthExpense / cap;
    final minus = ins.spendable < 0;
    final soft = C.on.withValues(alpha: 0.86);
    Widget side(String label, int v, Color c, TxType type) => Expanded(
          child: Bento(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            onTap: () => _open(context, HistoryScreen(type: type)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: T.label(13)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(rp(v), style: T.display(17, color: c)),
              ),
            ]),
          ),
        );
    return Column(children: [
      // Satu-satunya kartu berwarna penuh di Beranda: angka yang paling dicari.
      Bento(
        color: minus ? C.coral : C.accent,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Sisa uang', style: T.label(14, color: soft)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(rp(ins.spendable), style: T.display(38, color: C.on)),
          ),
          if (cap == 0 && !ins.hasAccounts) ...[
            const SizedBox(height: 6),
            Text('Catat pemasukan atau tambah rekening supaya sisa uang terhitung.',
                style: T.body(14, color: soft)),
          ],
          if (cap > 0) ...[
            const SizedBox(height: 14),
            ProgressLine(used, color: C.on, track: C.on.withValues(alpha: 0.18)),
            const SizedBox(height: 8),
            Text(
              '${pct(used)} ${ins.s.monthlyBudget > 0 ? 'budget' : 'pemasukan'} terpakai, '
              '${ins.daysLeft} hari lagi sampai akhir bulan',
              style: T.label(13, color: soft),
            ),
          ],
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        side('Masuk bulan ini', ins.monthIncome, C.mint, TxType.income),
        const SizedBox(width: 12),
        side('Keluar bulan ini', ins.monthExpense, C.coral, TxType.expense),
      ]),
    ]);
  }
}

/// Pengeluaran hari ini terhadap batas aman.
class _Today extends StatelessWidget {
  final Insights ins;
  final VoidCallback onTap;
  const _Today({required this.ins, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final left = ins.safeDaily - ins.todayExpense;
    final over = ins.safeDaily > 0 && left < 0;
    return Bento(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          ins.safeDaily == 0
              ? 'Hari ini belum ada batas'
              : over
                  ? 'Lewat ${rp(-left)} dari batas hari ini'
                  : 'Hari ini masih bisa pakai ${rp(left)}',
          style: T.body(15.5, weight: FontWeight.w600, color: over ? C.coral : C.text),
        ),
        const SizedBox(height: 2),
        Text(
          ins.safeDaily == 0
              ? 'Sudah keluar ${rp(ins.todayExpense)}'
              : 'Sudah keluar ${rp(ins.todayExpense)} dari ${rp(ins.safeDaily)}',
          style: T.body(13.5, color: C.muted),
        ),
        if (ins.safeDaily > 0) ...[
          const SizedBox(height: 12),
          ProgressLine(ins.todayProgress, color: over ? C.coral : C.accent),
        ],
      ]),
    );
  }
}

/// Satu daftar untuk cicilan, utang, tabungan bersama, dan target.
class _Plans extends StatelessWidget {
  const _Plans();

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    int owed(DebtKind k) => groupDebts(st.debts, k).fold(0, (a, p) => a + p.remaining);
    final utang = owed(DebtKind.utang), piutang = owed(DebtKind.piutang);
    final obl = st.obligations;
    final shared = st.sharedGoals;
    final goals = st.settings.goals;
    String goalText(String name, double p) => '$name, ${(p * 100).floor()}%';

    final rows = <(IconData, String, String, Widget)>[
      (
        Icons.event_repeat_rounded,
        'Cicilan & kewajiban',
        obl.items.isEmpty
            ? 'Belum ada'
            : obl.monthUnpaid > 0
                ? 'Belum dibayar bulan ini ${rp(obl.monthUnpaid)}'
                : 'Bulan ini sudah lunas',
        const ObligationsScreen(),
      ),
      (
        Icons.handshake_rounded,
        'Utang & piutang',
        utang == 0 && piutang == 0
            ? 'Tidak ada yang berjalan'
            : [
                if (utang > 0) 'Utangku ${rp(utang)}',
                if (piutang > 0) 'Orang berutang ${rp(piutang)}',
              ].join('\n'),
        const DebtsScreen(),
      ),
      (
        Icons.group_rounded,
        'Tabungan bersama',
        shared.isEmpty
            ? 'Menabung bareng teman'
            : [for (final g in shared.take(2)) goalText(g.name, g.progress)].join('\n'),
        const FriendsScreen(),
      ),
      (
        Icons.flag_rounded,
        'Target pribadi',
        goals.isEmpty
            ? 'Belum ada'
            : [for (final g in goals.take(2)) goalText(g.name, st.planFor(g).progress)]
                .join('\n'),
        const GoalsScreen(),
      ),
    ];
    return Bento(
      padding: EdgeInsets.zero,
      child: Column(children: [
        for (final (i, (icon, title, info, page)) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, indent: 52, endIndent: 16, color: C.stroke),
          InkWell(
            onTap: () => _open(context, page),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
              child: Row(children: [
                Icon(icon, size: 22, color: C.muted),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: T.body(15, weight: FontWeight.w600)),
                    Text(info, style: T.body(13.5, color: C.muted)),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: C.faint),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}

class AdviceCard extends StatelessWidget {
  final Advice a;
  const AdviceCard(this.a, {super.key});

  Color get toneColor => switch (a.tone) {
        Tone.good => C.mint,
        Tone.info => C.sky,
        Tone.warn => C.peach,
        Tone.bad => C.coral,
      };

  @override
  Widget build(BuildContext context) => Bento(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(AppIcons.of(a.icon), size: 22, color: toneColor),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.title, style: T.body(15.5, weight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(a.body, style: T.body(14, color: C.muted)),
            ]),
          ),
        ]),
      );
}
