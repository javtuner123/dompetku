import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import 'components.dart';
import 'home_screen.dart' show AdviceCard;

/// Rekomendasi: apa yang sebaiknya dilakukan dengan sisa uang.
class InsightScreen extends StatelessWidget {
  const InsightScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final ins = st.insights;
    final advice = ins.recommendations();
    final health = _healthScore(ins.savingsRate, ins.todayProgress,
        ins.projectedExpense, ins.monthIncome, ins.streak);

    final tone = health >= 70 ? C.mint : (health >= 45 ? C.peach : C.coral);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Text('Saran', style: T.display(26)),
        const SizedBox(height: 4),
        Text('Dihitung dari pola transaksimu bulan ini.',
            style: T.body(13.5, color: C.muted)),
        const SizedBox(height: 18),

        // Skor kesehatan keuangan
        Text('Skor dompet bulan ini', style: T.label(13.5)),
        const SizedBox(height: 2),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text('$health', style: T.display(40)),
          Text(' dari 100', style: T.body(15, color: C.muted)),
          const Spacer(),
          Text(
            health >= 70 ? 'Sehat' : (health >= 45 ? 'Bisa lebih baik' : 'Perlu dihemat'),
            style: T.body(15, weight: FontWeight.w600, color: tone),
          ),
        ]),
        const SizedBox(height: 10),
        ProgressLine(health / 100, color: tone),
        const SizedBox(height: 12),
        Text(
          [
            if (ins.monthIncome > 0) 'Tersisa ${pct(ins.savingsRate)} dari pemasukan.',
            'Perkiraan pengeluaran sampai akhir bulan ${rp(ins.projectedExpense)}.',
          ].join(' '),
          style: T.body(14, color: C.muted),
        ),
        const SizedBox(height: 22),

        for (final a in advice) ...[
          AdviceCard(a),
          const SizedBox(height: 12),
        ],

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Text(
            'Dihitung dengan aturan umum mengatur uang, dari data yang kamu catat. '
            'Ini tidak menggantikan nasihat perencana keuangan.',
            style: T.body(12.5, color: C.faint),
          ),
        ),
      ],
    );
  }

  int _healthScore(double savingsRate, double today, int projected, int income,
      int streak) {
    if (income == 0) return streak > 0 ? 40 : 30;
    var s = 0.0;
    s += (savingsRate.clamp(-0.2, 0.3) + 0.2) / 0.5 * 50; // 0..50
    s += (1 - (projected / income).clamp(0.5, 1.2) + 0.2) / 0.7 * 30; // 0..30
    s += (streak.clamp(0, 14) / 14) * 20; // 0..20
    return s.round().clamp(0, 100);
  }
}
