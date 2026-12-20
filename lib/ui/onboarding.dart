import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../services/notification_service.dart';
import '../state/app_state.dart';
import 'components.dart';

class Onboarding extends StatefulWidget {
  const Onboarding({super.key});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  late final name =
      TextEditingController(text: context.read<AppState>().settings.name);

  Future<void> _start() async {
    final st = context.read<AppState>();
    await NotificationService.requestPermission();
    await st.completeOnboarding(st.settings.copyWith(
      name: name.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
        body: AuroraBackground(
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
              children: [
                // Kolase bento dekoratif
                SizedBox(
                  height: 220,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(
                      flex: 3,
                      child: Bento(
                        color: C.lime,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Icon(Icons.account_balance_wallet_rounded,
                                size: 34, color: Colors.black),
                            Text('Catat.\nAudit.\nTumbuh.',
                                style: T.display(26, color: Colors.black)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: Column(children: [
                        Expanded(
                          child: Bento(
                            color: C.lavender,
                            child: Center(
                                child: Ring(
                                    value: 0.68,
                                    size: 64,
                                    stroke: 8,
                                    color: Colors.black)),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: Bento(
                            color: C.coral,
                            child: Center(
                                child: Icon(Icons.bar_chart_rounded,
                                    size: 34, color: Colors.black)),
                          ),
                        ),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 36),
                Text('Dompetku', style: T.display(42)),
                const SizedBox(height: 8),
                Text(
                    'Satu langkah lagi: mau dipanggil siapa?',
                    style: T.body(15, color: C.muted)),
                const SizedBox(height: 28),
                TextField(
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  style: T.body(16),
                  maxLength: 24,
                  decoration: const InputDecoration(
                      hintText: 'Nama panggilan', counterText: ''),
                ),
                const SizedBox(height: 28),
                Pressable(
                  onTap: _start,
                  child: Container(
                    height: 62,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: C.lime,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                            color: C.lime.withValues(alpha: 0.4),
                            blurRadius: 28,
                            offset: const Offset(0, 10))
                      ],
                    ),
                    child: Text('Mulai sekarang →',
                        style: T.display(18, color: Colors.black)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
