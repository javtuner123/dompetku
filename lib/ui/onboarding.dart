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
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 72, 24, 24),
            children: [
              Text('Mau dipanggil siapa?', style: T.display(28)),
              const SizedBox(height: 8),
              Text(
                'Dipakai untuk menyapamu, dan sebagai nama yang dilihat temanmu '
                'kalau kalian menabung bersama.',
                style: T.body(15, color: C.muted),
              ),
              const SizedBox(height: 28),
              TextField(
                controller: name,
                textCapitalization: TextCapitalization.words,
                style: T.body(16),
                maxLength: 24,
                onSubmitted: (_) => _start(),
                decoration: const InputDecoration(
                    labelText: 'Nama panggilan', counterText: ''),
              ),
              const SizedBox(height: 20),
              PrimaryButton('Mulai mencatat', _start),
            ],
          ),
        ),
      );
}
