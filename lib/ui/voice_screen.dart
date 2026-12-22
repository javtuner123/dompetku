import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/settings_store.dart';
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
  bool online = false;

  @override
  void initState() {
    super.initState();
    _loadOnline();
  }

  Future<void> _loadOnline() async {
    final v = await SettingsStore.voiceOnline();
    if (mounted) setState(() => online = v);
  }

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
      await _loadOnline(); // bisa berubah dari layar bicara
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
              'Dompetku mendahulukan mesin suara di dalam HP-mu. Bahasa '
              'Indonesia perlu diunduh sekali.',
              style: body,
            ),
            const SectionTitle('Unduh bahasa Indonesia'),
            Text(
              'Ketuk "Coba bicara" di bawah. Kalau HP-mu mendukung, tombol unduh '
              'muncul di sana. Kalau tidak, buka pengaturan suara HP, ketuk ikon roda gigi di samping mesin '
              'suara, pilih pengenalan suara offline, lalu unduh Indonesia. '
              'Nama menunya bisa sedikit berbeda di tiap HP.',
              style: body,
            ),
            const SizedBox(height: 12),
            PrimaryButton('Buka pengaturan suara HP', _openSettings),
            const SectionTitle('Pastikan sudah offline'),
            Text(
              'Matikan pilihan internet di bawah, lalu coba bicara dalam mode '
              'pesawat. Kalau kalimatmu muncul, suaramu diolah di HP.',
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
            const SizedBox(height: 22),
            Bento(
              padding: const EdgeInsets.all(6),
              child: SwitchListTile(
                value: online,
                activeThumbColor: C.on,
                activeTrackColor: C.accent,
                title: Text('Boleh pakai internet',
                    style: T.body(15, weight: FontWeight.w600)),
                subtitle: Text(
                  'Dipakai hanya kalau suara offline belum siap. Suaramu bisa '
                  'dikirim ke mesin suara HP, biasanya Google.',
                  style: T.label(12.5),
                ),
                onChanged: (v) async {
                  setState(() => online = v);
                  await SettingsStore.setVoiceOnline(v);
                },
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Setelah jadi teks, kalimatmu dibaca sepenuhnya oleh Dompetku di '
              'HP ini, tanpa AI.',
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
