import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../services/voice_service.dart';
import 'components.dart';
import 'voice_sheets.dart';

/// Menyiapkan suara tanpa internet: unduh bahasa, lalu coba.
class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key});
  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  String? result;
  bool failed = false;

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _openSettings() async {
    if (!await VoiceService.openSettings()) {
      _say('Buka Pengaturan HP, lalu cari "input suara".');
    }
  }

  Future<void> _try() async {
    try {
      final t = await VoiceService.listen();
      if (t == null || !mounted) return;
      setState(() {
        result = t;
        failed = false;
      });
    } on VoiceUnavailable {
      _say('Input suara tidak tersedia di HP ini.');
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = T.body(14.5, color: C.muted);
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const BackHeader('Suara tanpa internet'),
            const SizedBox(height: 8),
            Text(
              'Dompetku meminta mesin suara di HP-mu bekerja tanpa internet. '
              'Bahasa Indonesia perlu diunduh sekali di pengaturan HP.',
              style: body,
            ),
            const SectionTitle('Unduh bahasa Indonesia'),
            Text(
              'Di halaman yang terbuka, ketuk ikon roda gigi di samping mesin '
              'suara, pilih pengenalan suara offline, lalu unduh Indonesia. '
              'Nama menunya bisa sedikit berbeda di tiap HP.',
              style: body,
            ),
            const SizedBox(height: 12),
            PrimaryButton('Buka pengaturan suara HP', _openSettings),
            const SectionTitle('Pastikan sudah offline'),
            Text(
              'Nyalakan mode pesawat, lalu coba bicara. Kalau kalimatmu muncul '
              'di bawah, suaramu diolah di HP.',
              style: body,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(onPressed: _try, child: const Text('Coba bicara')),
            ),
            if (failed || result != null) ...[
              const SizedBox(height: 12),
              Text(failed ? 'Belum terbaca' : 'Terbaca', style: T.label(13)),
              const SizedBox(height: 2),
              Text(
                failed ? 'Cek lagi unduhan bahasanya, lalu coba lagi.' : result!,
                style: T.body(16),
              ),
            ],
            const SectionTitle('Yang perlu diketahui'),
            Text(
              'Kalau bahasanya belum diunduh dan HP sedang online, mesin suara '
              'bisa memakai internet. Setelah jadi teks, kalimatmu dibaca '
              'sepenuhnya oleh Dompetku di HP ini, tanpa AI.',
              style: body,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => showVoiceExamples(context),
                child: const Text('Lihat contoh kalimat'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
