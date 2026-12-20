import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/app_state.dart';
import 'components.dart';

/// Menutupi seluruh aplikasi (termasuk sheet/dialog) sampai pemilik HP
/// memverifikasi dengan sidik jari / wajah / PIN layar.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    // Langsung munculkan dialog verifikasi.
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (busy || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    final e = await context.read<AppState>().unlock();
    if (!mounted) return;
    setState(() {
      busy = false;
      error = e;
    });
  }

  // Layar kunci berada di atas Navigator, jadi konfirmasi ditampilkan
  // langsung di sini (dialog biasa akan tertutup layar kunci).
  bool confirmSignOut = false;

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    return Material(
      color: C.bg,
      child: AuroraBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(children: [
              const Spacer(flex: 3),
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: C.lime,
                  borderRadius: BorderRadius.circular(32),
                  boxShadow: [
                    BoxShadow(
                        color: C.lime.withValues(alpha: 0.35),
                        blurRadius: 40,
                        spreadRadius: 2),
                  ],
                ),
                child: const Icon(Icons.lock_rounded, size: 44, color: Colors.black),
              ),
              const SizedBox(height: 28),
              Text('Dompetku terkunci', style: T.display(28)),
              const SizedBox(height: 8),
              Text(
                st.email == null
                    ? 'Verifikasi untuk melihat keuanganmu'
                    : 'Verifikasi untuk membuka ${st.email}',
                textAlign: TextAlign.center,
                style: T.body(14.5, color: C.muted),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 44,
                child: error == null
                    ? null
                    : Text(error!,
                        textAlign: TextAlign.center,
                        style: T.body(13.5, color: C.coral)),
              ),
              const Spacer(flex: 2),
              if (confirmSignOut) ...[
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: C.surface,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(children: [
                    Text('Keluar akun?', style: T.display(18)),
                    const SizedBox(height: 6),
                    Text(
                      'Data di HP ini dihapus. Data yang sudah tersinkron tetap '
                      'aman di cloud dan kembali setelah kamu masuk lagi dengan password.',
                      textAlign: TextAlign.center,
                      style: T.body(13.5, color: C.muted),
                    ),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => setState(() => confirmSignOut = false),
                          child: const Text('Batal'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: C.coral, foregroundColor: Colors.black),
                          onPressed: () => context.read<AppState>().signOut(),
                          child: const Text('Keluar'),
                        ),
                      ),
                    ]),
                  ]),
                ),
              ] else ...[
                SizedBox(
                  width: double.infinity,
                  height: 60,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: C.lime,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(22)),
                    ),
                    onPressed: busy ? null : _unlock,
                    icon: const Icon(Icons.fingerprint_rounded),
                    label: Text('Buka kunci', style: T.display(18, color: Colors.black)),
                  ),
                ),
                const SizedBox(height: 10),
                if (st.requiresLogin)
                  TextButton(
                    onPressed: busy ? null : () => setState(() => confirmSignOut = true),
                    child: Text('Tidak bisa membuka? Keluar akun',
                        style: T.label(13, color: C.muted)),
                  ),
              ],
              const SizedBox(height: 18),
            ]),
          ),
        ),
      ),
    );
  }
}
