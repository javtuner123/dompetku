import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/backup.dart';
import '../data/settings_store.dart';
import '../services/backup_service.dart';
import '../state/app_state.dart';
import 'components.dart';

/// Simpan semua catatan ke satu file, atau pulihkan dari file itu.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});
  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  DateTime? last;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _loadLast();
  }

  Future<void> _loadLast() async {
    final t = await SettingsStore.lastBackup();
    if (mounted) setState(() => last = t);
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await fn();
    } on BackupError catch (e) {
      _say(e.message);
    } catch (_) {
      _say('Gagal. Coba sekali lagi.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save() => _run(() async {
        if (!await BackupService.save()) return;
        await _loadLast();
        _say('Cadangan tersimpan');
      });

  Future<void> _restore() => _run(() async {
        final st = context.read<AppState>();
        final f = await BackupService.open();
        if (f == null) return;
        final plan = await BackupService.plan(f.backup);
        if (!mounted) return;
        final undelete = await showAppSheet<bool>(
          context,
          (_) => RestoreSheet(f.backup, plan, otherAccount: f.otherAccount),
        );
        if (undelete == null) return;
        final n = await st.restoreBackup(f.backup, undelete: undelete);
        _say('${countLabel(n)} catatan dipulihkan');
      });

  @override
  Widget build(BuildContext context) {
    final body = T.body(14.5, color: C.muted);
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const BackHeader('Cadangan data'),
            const SizedBox(height: 8),
            Text(
              'Semua catatanmu disimpan ke satu file. Berguna kalau akunmu '
              'tidak bisa dibuka lagi atau server bermasalah.',
              style: body,
            ),
            const SectionTitle('Simpan cadangan'),
            Text(
              last == null
                  ? 'Belum pernah disimpan dari HP ini.'
                  : 'Terakhir disimpan ${fullDate(last!)}.',
              style: T.body(15, weight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'Pilih Google Drive atau pindahkan filenya ke luar HP, supaya '
              'tetap ada kalau HP hilang. Isinya tidak dikunci password, jadi '
              'simpan di tempat yang hanya bisa kamu buka.',
              style: body,
            ),
            const SizedBox(height: 14),
            PrimaryButton('Simpan cadangan', busy ? null : _save),
            const SectionTitle('Pulihkan'),
            Text(
              'Catatan yang hilang ditambahkan dari file. Yang sekarang ada di '
              'HP tidak diubah. Kamu bisa mengecek isinya dulu.',
              style: body,
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton(
                onPressed: busy ? null : _restore,
                child: const Text('Pilih file cadangan'),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Tabungan bersama dan daftar teman tidak ikut, karena juga milik '
              'temanmu dan tersimpan di server.',
              style: T.body(13, color: C.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Isi cadangan dan apa yang akan ditambahkan. Hasil: ikut mengembalikan yang
/// pernah dihapus atau tidak; null = batal.
class RestoreSheet extends StatefulWidget {
  final Backup backup;
  final RestorePlan plan;
  final bool otherAccount;
  const RestoreSheet(this.backup, this.plan, {super.key, this.otherAccount = false});
  @override
  State<RestoreSheet> createState() => _RestoreSheetState();
}

class _RestoreSheetState extends State<RestoreSheet> {
  bool undelete = false;

  static const _names = {
    'transactions': 'Transaksi',
    'accounts': 'Rekening',
    'transfers': 'Pindah saldo',
    'debts': 'Utang & piutang',
    'items': 'Target, cicilan, kategori, kata',
  };

  @override
  Widget build(BuildContext context) {
    final b = widget.backup, p = widget.plan;
    final n = p.added + (undelete ? p.removed : 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Cadangan ${fullDate(b.created)}', style: T.display(20)),
      const SizedBox(height: 6),
      Text(
        n == 0 && p.removed == 0
            ? 'Semua isinya sudah ada di HP ini.'
            : 'Catatan yang sekarang ada tidak diubah.',
        style: T.body(14.5, color: C.muted),
      ),
      const SizedBox(height: 16),
      Row(children: [
        const Expanded(child: SizedBox()),
        for (final (w, s) in const [(72.0, 'Di file'), (86.0, 'Ditambah')])
          Container(
            width: w,
            padding: const EdgeInsets.only(left: 12),
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(s, style: T.label(13)),
            ),
          ),
      ]),
      for (final t in Backup.tables)
        if (b.count(t) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              Expanded(child: Text(_names[t]!, style: T.body(15))),
              SizedBox(
                width: 72,
                child: Text(countLabel(b.count(t)), textAlign: TextAlign.end, style: T.body(15, color: C.muted)),
              ),
              SizedBox(
                width: 86,
                child: Text(countLabel(p.missing[t] ?? 0),
                    textAlign: TextAlign.end, style: T.body(15, weight: FontWeight.w600)),
              ),
            ]),
          ),
      if (p.removed > 0) ...[
        const SizedBox(height: 10),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: undelete,
          activeThumbColor: C.on,
          activeTrackColor: C.accent,
          title: Text('Kembalikan yang pernah dihapus',
              style: T.body(15, weight: FontWeight.w600)),
          subtitle: Text(
              '${countLabel(p.removed)} catatan. Saldo rekening ikut berubah.',
              style: T.label(12.5)),
          onChanged: (v) => setState(() => undelete = v),
        ),
      ],
      if (widget.otherAccount) ...[
        const SizedBox(height: 12),
        Text(
          'Cadangan ini dari akun lain. Isinya disalin ke akun yang sekarang '
          'kamu pakai.',
          style: T.body(14, color: C.peach),
        ),
      ],
      if (b.broken > 0) ...[
        const SizedBox(height: 12),
        Text('${countLabel(b.broken)} catatan rusak di file ini dilewati.',
            style: T.body(14, color: C.peach)),
      ],
      const SizedBox(height: 18),
      PrimaryButton(
        n == 0 ? 'Tidak ada yang ditambahkan' : 'Pulihkan ${countLabel(n)} catatan',
        n == 0 ? null : () => Navigator.pop(context, undelete),
      ),
    ]);
  }
}
