import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/app_state.dart';
import 'components.dart';

/// Kartu "Versi baru tersedia" (muncul hanya bila ada update).
class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final u = st.update;
    if (u == null) return const SizedBox.shrink();
    final busy = st.updateProgress != null;
    final mb = u.size > 0 ? ' · ${(u.size / 1048576).toStringAsFixed(0)} MB' : '';

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Bento(
        color: C.lavender.withValues(alpha: 0.14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconTile(Icons.system_update_rounded, color: C.lavender, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Versi baru tersedia', style: T.display(16)),
                Text('Versi ${u.version} (build ${u.build})$mb', style: T.label(12)),
              ]),
            ),
          ]),
          if (u.notes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(u.notes,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: T.body(13, color: C.muted)),
          ],
          const SizedBox(height: 12),
          if (busy) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: st.updateProgress == 0 ? null : st.updateProgress,
                minHeight: 8,
                backgroundColor: C.surface2,
                color: C.lavender,
              ),
            ),
            const SizedBox(height: 6),
            Text('Mengunduh ${((st.updateProgress ?? 0) * 100).floor()}%…',
                style: T.label(12)),
          ] else
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: C.lavender,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: st.applyUpdate,
                icon: const Icon(Icons.download_rounded),
                label: Text('Perbarui', style: T.display(15, color: Colors.black)),
              ),
            ),
          if (st.updateError != null) ...[
            const SizedBox(height: 8),
            Text(st.updateError!, style: T.body(12.5, color: C.coral)),
          ],
          const SizedBox(height: 6),
          Text('Data tidak hilang. Android akan meminta konfirmasi "Instal".',
              style: T.label(11.5)),
        ]),
      ),
    );
  }
}

/// Baris versi + "Cek update" di Pengaturan.
class VersionRow extends StatefulWidget {
  const VersionRow({super.key});
  @override
  State<VersionRow> createState() => _VersionRowState();
}

class _VersionRowState extends State<VersionRow> {
  bool checking = false;
  String? msg;

  Future<void> _check() async {
    final st = context.read<AppState>();
    setState(() {
      checking = true;
      msg = null;
    });
    await st.checkUpdate(force: true);
    if (!mounted) return;
    setState(() {
      checking = false;
      msg = st.updateError ??
          (st.update == null ? 'Kamu sudah memakai versi terbaru.' : null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final v = st.version;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: checking ? null : _check,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(children: [
            const Icon(Icons.system_update_rounded, size: 22, color: C.muted),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Cek update', style: T.body(15, weight: FontWeight.w600)),
                Text(v == null ? 'Versi —' : 'Versi ${v.name} (build ${v.code})',
                    style: T.label(12)),
              ]),
            ),
            if (checking)
              const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: C.lime))
            else
              const Icon(Icons.chevron_right_rounded, size: 22, color: C.faint),
          ]),
        ),
      ),
      if (msg != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Text(msg!, style: T.body(12.5, color: C.muted)),
        ),
    ]);
  }
}
