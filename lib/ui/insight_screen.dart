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

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 140),
      children: [
        Text('Saran', style: T.display(30)),
        const SizedBox(height: 4),
        Text('Dihitung dari pola transaksimu bulan ini.',
            style: T.body(13.5, color: C.muted)),
        const SizedBox(height: 18),

        // Skor kesehatan keuangan
        Bento(
          gradient: const LinearGradient(
            colors: [Color(0xFF2A2350), C.surface],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          child: Row(children: [
            Ring(
              value: health / 100,
              size: 104,
              stroke: 11,
              color: health >= 70 ? C.lime : (health >= 45 ? C.peach : C.coral),
              center: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('$health', style: T.display(30)),
                Text('/100', style: T.label(10.5)),
              ]),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Skor Dompet', style: T.label(12.5)),
                const SizedBox(height: 4),
                Text(
                    health >= 70
                        ? 'Sehat & terkendali'
                        : health >= 45
                            ? 'Lumayan, ada celah'
                            : 'Perlu rem darurat',
                    style: T.display(18)),
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  Chip2('Tabung ${ins.monthIncome == 0 ? '—' : pct(ins.savingsRate)}'),
                  Chip2('Proyeksi ${rpShort(ins.projectedExpense)}'),
                ]),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),

        for (final a in advice) ...[
          AdviceCard(a),
          const SizedBox(height: 12),
        ],

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Text(
            'Saran di atas adalah aturan budgeting umum (dana darurat, 50/30/20, dll.) '
            'berdasarkan data yang kamu catat — bukan nasihat keuangan/investasi profesional.',
            style: T.body(11.5, color: C.faint),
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
