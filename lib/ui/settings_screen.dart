import 'update_card.dart';
import 'debts_ui.dart';
import 'friends_ui.dart';
import 'learned_screen.dart';
import 'obligations_ui.dart';
import 'accounts.dart';
import 'backup_screen.dart';
import 'categories_ui.dart';
import 'salary_settings.dart';
import 'theme_screen.dart';
import 'voice_screen.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/debts.dart';
import '../services/widget_service.dart';
import '../state/app_state.dart';
import 'components.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final s = st.settings;

    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            const BackHeader('Pengaturan'),

            if (st.requiresLogin) ...[
              const SectionTitle('Akun'),
              const _AccountCard(),
            ],

            const SectionTitle('Tampilan'),
            Bento(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: _row(
                Icons.palette_rounded,
                'Tema',
                '${st.themeMode.label}, ${st.themeAccent.label.toLowerCase()}',
                () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const ThemeScreen())),
              ),
            ),

            const SectionTitle('Keamanan'),
            Bento(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Column(children: [
                SwitchListTile(
                  value: st.appLock,
                  activeThumbColor: C.on,
                  activeTrackColor: C.accent,
                  title: Text('Kunci aplikasi',
                      style: T.body(15, weight: FontWeight.w600)),
                  subtitle: Text(
                      'Sidik jari / wajah / PIN HP setiap membuka, dan setelah '
                      '30 detik di background. Shortcut tetap bisa mencatat.',
                      style: T.label(12)),
                  onChanged: (v) async {
                    final m = ScaffoldMessenger.of(context);
                    final err = await st.setAppLock(v);
                    if (err != null) m.showSnackBar(SnackBar(content: Text(err)));
                  },
                ),
                SwitchListTile(
                  value: st.secureScreen,
                  activeThumbColor: C.on,
                  activeTrackColor: C.accent,
                  title: Text('Sembunyikan dari recent apps',
                      style: T.body(15, weight: FontWeight.w600)),
                  subtitle: Text(
                      'Isi aplikasi tidak terlihat di daftar aplikasi terbuka '
                      'dan tidak bisa di-screenshot / direkam layar.',
                      style: T.label(12)),
                  onChanged: st.setSecureScreen,
                ),
              ]),
            ),

            const SectionTitle('Keuangan & profil'),
            Bento(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Column(children: [
                _row(Icons.account_balance_rounded, 'Rekening & kantong', '${st.accounts.length} rekening',
                    () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AccountsScreen()))),
                _row(Icons.group_rounded, 'Teman & tabungan bersama', '',
                    () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const FriendsScreen()))),
                _row(Icons.handshake_rounded, 'Utang & piutang', '',
                    () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const DebtsScreen()))),
                _row(Icons.event_repeat_rounded, 'Cicilan & kewajiban',
                    s.obligations.isEmpty ? 'Belum ada' : '${s.obligations.length} kewajiban',
                    () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ObligationsScreen()))),
                _row(Icons.person_rounded, 'Nama panggilan', s.name.isEmpty ? 'Belum diisi' : s.name,
                    () async {
                  final v = await _textDialog(context, 'Nama panggilan', s.name);
                  if (v != null && v.isNotEmpty) st.updateSettings(s.copyWith(name: v));
                }),
                _row(Icons.tune_rounded, 'Budget pengeluaran / bulan',
                    s.monthlyBudget == 0 ? 'Belum diatur' : rp(s.monthlyBudget), () async {
                  final v = await _numberDialog(context, 'Budget bulanan', s.monthlyBudget);
                  if (v != null) st.updateSettings(s.copyWith(monthlyBudget: v));
                }),
                _row(Icons.health_and_safety_rounded, 'Dana darurat terkumpul', rp(s.emergencyFund), () async {
                  final v = await _numberDialog(context, 'Dana darurat saat ini', s.emergencyFund);
                  if (v != null) st.updateSettings(s.copyWith(emergencyFund: v));
                }),
              ]),
            ),

            const SectionTitle('Gaji otomatis'),
            const SalarySettingsCard(),

            const SectionTitle('Reminder harian'),
            Bento(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Column(children: [
                SwitchListTile(
                  value: s.reminderOn,
                  activeThumbColor: C.on,
                  activeTrackColor: C.accent,
                  title: Text('Ingatkan audit harian', style: T.body(15, weight: FontWeight.w600)),
                  subtitle: Text('Notifikasi setiap hari', style: T.label(12)),
                  onChanged: (v) => st.updateSettings(s.copyWith(reminderOn: v)),
                ),
                _row(Icons.alarm_rounded, 'Jam reminder',
                    '${s.reminderHour.toString().padLeft(2, '0')}:${s.reminderMinute.toString().padLeft(2, '0')}',
                    () async {
                  final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(hour: s.reminderHour, minute: s.reminderMinute),
                  );
                  if (t != null) {
                    st.updateSettings(
                        s.copyWith(reminderHour: t.hour, reminderMinute: t.minute));
                  }
                }),
              ]),
            ),

            const SectionTitle('Shortcut home screen'),
            Bento(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Column(children: [
                SwitchListTile(
                  value: s.widgetPrivacy,
                  activeThumbColor: C.on,
                  activeTrackColor: C.accent,
                  title: Text('Sembunyikan nominal di shortcut',
                      style: T.body(15, weight: FontWeight.w600)),
                  subtitle: Text('Tampil "Rp •••" agar aman dilihat orang lain',
                      style: T.label(12)),
                  onChanged: (v) => st.updateSettings(s.copyWith(widgetPrivacy: v)),
                ),
                _row(Icons.widgets_rounded, 'Pasang shortcut ke home screen', '', () async {
                  final ok = await HomeWidget.isRequestPinWidgetSupported() ?? false;
                  if (ok) {
                    await HomeWidget.requestPinWidget(
                        androidName: WidgetService.androidProvider);
                  } else if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text(
                            'Tahan layar home, pilih Widget, lalu cari "Dompetku".')));
                  }
                }),
              ]),
            ),

            const SectionTitle('Suara dan tebakan kategori'),
            Bento(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Column(children: [
                _row(Icons.mic_rounded, 'Suara tanpa internet', '',
                    () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const VoiceScreen()))),
                _row(
                    Icons.category_rounded,
                    'Kategori buatanku',
                    '',
                    () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const CategoriesScreen()))),
                _row(
                    Icons.bookmark_rounded,
                    'Kata yang diingat',
                    st.learned.isEmpty ? '' : '${st.learned.length}',
                    () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const LearnedScreen()))),
              ]),
            ),

            const SectionTitle('Aplikasi'),
            const UpdateCard(),
            Bento(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Column(children: [
                _row(Icons.save_rounded, 'Cadangan data', '',
                    () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const BackupScreen()))),
                const VersionRow(),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(IconData icon, String title, String value, VoidCallback onTap) =>
      InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(children: [
            Icon(icon, size: 22, color: C.muted),
            const SizedBox(width: 14),
            // Nilainya turun ke baris berikut bila tidak muat di samping.
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  Text(title, style: T.body(15, weight: FontWeight.w600)),
                  if (value.isNotEmpty) Text(value, style: T.label(13)),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, size: 22, color: C.faint),
          ]),
        ),
      );
}

class _AccountCard extends StatelessWidget {
  const _AccountCard();

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final (icon, text, color) = switch (st.syncState) {
      SyncState.syncing => (Icons.sync_rounded, 'Menyinkronkan…', C.sky),
      SyncState.offline => (Icons.cloud_off_rounded,
          st.pending > 0
              ? 'Offline · ${st.pending} catatan akan dikirim otomatis saat online'
              : 'Offline · data tetap tersimpan di HP',
          C.peach),
      SyncState.error => (Icons.warning_amber_rounded, 'Gagal sync · dicoba ulang otomatis', C.peach),
      SyncState.idle => (Icons.cloud_done_rounded,
          st.pending > 0
              ? '${st.pending} catatan menunggu dikirim'
              : 'Tersinkron otomatis${st.lastSyncAt == null ? '' : ' · ${timeLabel(st.lastSyncAt!)}'}',
          C.mint),
    };
    return Bento(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: C.accent.withValues(alpha: 0.15), shape: BoxShape.circle),
            child: Text(
                (st.settings.name.isNotEmpty ? st.settings.name : (st.email ?? '?'))
                    .characters
                    .first
                    .toUpperCase(),
                style: T.display(18, color: C.accent)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(st.settings.name.isEmpty ? 'Akun' : st.settings.name,
                  style: T.body(15, weight: FontWeight.w600)),
              Text(st.email ?? '', style: T.label(12.5)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: T.body(13, color: color))),
          ]),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: TextButton(
            onPressed: () => _logout(context),
            child: Text('Keluar dari akun', style: T.label(14, color: C.coral)),
          ),
        ),
      ]),
    );
  }

  Future<void> _logout(BuildContext context) async {
    final st = context.read<AppState>();
    final warn = st.pending > 0
        ? '\n\nPerhatian: ada ${st.pending} catatan yang belum terkirim ke cloud. Jika HP sedang offline, catatan itu akan hilang.'
        : st.debtsLocal && st.debts.length > Debt.profileMax
        ? '\n\nPerhatian: sebagian riwayat utang piutang belum tersimpan di cloud dan akan hilang. Jalankan ulang supabase/schema.sql di Supabase dulu.'
        : st.transfersLocal && st.transfers.isNotEmpty
        ? '\n\nPerhatian: riwayat pindah saldo belum tersimpan di cloud dan akan hilang. Saldo rekeningmu tetap aman.'
        : '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: C.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Keluar dari akun?', style: T.display(20)),
        content: Text(
            'Data di HP ini akan dihapus. Datamu tetap aman di cloud dan muncul lagi saat kamu masuk.$warn',
            style: T.body(14, color: C.muted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: C.coral, foregroundColor: C.on),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    await st.signOut();
  }
}

Future<String?> _textDialog(BuildContext context, String title, String initial) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      backgroundColor: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(title, style: T.display(20)),
      content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 24,
          textCapitalization: TextCapitalization.words),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')),
        FilledButton(
            style: FilledButton.styleFrom(backgroundColor: C.accent, foregroundColor: C.on),
            onPressed: () => Navigator.pop(d, c.text.trim()),
            child: const Text('Simpan')),
      ],
    ),
  );
}

Future<int?> _numberDialog(BuildContext context, String title, int initial) {
  final c = TextEditingController(text: initial == 0 ? '' : '$initial');
  return showDialog<int>(
    context: context,
    builder: (d) => AlertDialog(
      backgroundColor: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(title, style: T.display(20)),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(12),
        ],
        decoration: const InputDecoration(
            prefixText: 'Rp ', helperText: 'Kosongkan / 0 untuk menonaktifkan'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')),
        FilledButton(
            style: FilledButton.styleFrom(backgroundColor: C.accent, foregroundColor: C.on),
            onPressed: () => Navigator.pop(d, int.tryParse(c.text) ?? 0),
            child: const Text('Simpan')),
      ],
    ),
  );
}
