import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/sync_service.dart';
import '../state/app_state.dart';
import 'components.dart';

enum _Mode { masuk, daftar, kodeDaftar, lupa, kodeReset }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  _Mode mode = _Mode.masuk;
  final name = TextEditingController();
  final email = TextEditingController();
  final pass = TextEditingController();
  final code = TextEditingController();
  final newPass = TextEditingController();
  bool busy = false;
  bool showPass = false;
  String? error;
  String? info;

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  String? _validate() {
    final e = email.text.trim();
    if (!_emailRe.hasMatch(e)) return 'Format email tidak valid.';
    switch (mode) {
      case _Mode.masuk:
        if (pass.text.isEmpty) return 'Password wajib diisi.';
      case _Mode.daftar:
        if (name.text.trim().isEmpty) return 'Nama wajib diisi.';
        if (pass.text.length < 8) return 'Password minimal 8 karakter.';
        if (!RegExp(r'[A-Za-z]').hasMatch(pass.text) ||
            !RegExp(r'\d').hasMatch(pass.text)) {
          return 'Password harus berisi huruf dan angka.';
        }
      case _Mode.kodeDaftar:
        if (code.text.trim().length < 6) return 'Masukkan kode dari email.';
      case _Mode.lupa:
        break;
      case _Mode.kodeReset:
        if (code.text.trim().length < 6) return 'Masukkan kode dari email.';
        if (newPass.text.length < 8) return 'Password baru minimal 8 karakter.';
    }
    return null;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final v = _validate();
    if (v != null) {
      setState(() => error = v);
      return;
    }
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    final st = context.read<AppState>();
    AuthOutcome r;
    switch (mode) {
      case _Mode.masuk:
        r = await SyncService.signIn(email.text, pass.text);
      case _Mode.daftar:
        r = await SyncService.signUp(name.text, email.text, pass.text);
        if (r.ok && r.needsCode) {
          setState(() {
            busy = false;
            mode = _Mode.kodeDaftar;
            info = 'Kode verifikasi dikirim ke ${email.text.trim()}. Cek juga folder spam.';
          });
          return;
        }
      case _Mode.kodeDaftar:
        r = await SyncService.verifySignup(email.text, code.text);
      case _Mode.lupa:
        r = await SyncService.sendResetCode(email.text);
        if (r.ok) {
          setState(() {
            busy = false;
            mode = _Mode.kodeReset;
            info = 'Jika email terdaftar, kode reset sudah dikirim ke ${email.text.trim()}.';
          });
          return;
        }
      case _Mode.kodeReset:
        r = await SyncService.resetPassword(email.text, code.text, newPass.text);
    }
    if (!mounted) return;
    if (!r.ok) {
      setState(() {
        busy = false;
        error = r.error;
      });
      return;
    }
    pass.clear();
    newPass.clear();
    code.clear();
    await st.afterAuthenticated();
  }

  void _go(_Mode m) => setState(() {
        mode = m;
        error = null;
        info = null;
      });

  @override
  Widget build(BuildContext context) {
    final (title, subtitle, cta) = switch (mode) {
      _Mode.masuk => ('Selamat datang', 'Masuk untuk melanjutkan catatan keuanganmu.', 'Masuk'),
      _Mode.daftar => ('Buat akun', 'Datamu tersimpan aman di cloud & bisa dipakai di HP lain.', 'Daftar'),
      _Mode.kodeDaftar => ('Verifikasi email', 'Masukkan 6 digit kode yang kami kirim.', 'Verifikasi'),
      _Mode.lupa => ('Lupa password', 'Kami kirim kode reset ke emailmu.', 'Kirim kode'),
      _Mode.kodeReset => ('Password baru', 'Masukkan kode dari email & password baru.', 'Simpan password'),
    };

    return Scaffold(
      backgroundColor: C.bg,
      body: AuroraBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 36, 24, 24),
            children: [
              Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: C.lime, borderRadius: BorderRadius.circular(18)),
                  child: const Icon(Icons.account_balance_wallet_rounded,
                      size: 26, color: Colors.black),
                ),
                const SizedBox(width: 12),
                Text('Dompetku', style: T.display(26)),
              ]),
              const SizedBox(height: 40),
              Text(title, style: T.display(34)),
              const SizedBox(height: 8),
              Text(subtitle, style: T.body(15, color: C.muted)),
              const SizedBox(height: 28),

              if (mode == _Mode.masuk || mode == _Mode.daftar) _tabs(),
              if (mode == _Mode.masuk || mode == _Mode.daftar)
                const SizedBox(height: 16),

              if (mode == _Mode.daftar) ...[
                _field(name, 'Nama panggilan',
                    icon: Icons.person_rounded,
                    caps: TextCapitalization.words,
                    maxLength: 24),
                const SizedBox(height: 12),
              ],
              _field(email, 'Email',
                  icon: Icons.alternate_email_rounded,
                  type: TextInputType.emailAddress,
                  enabled: mode != _Mode.kodeDaftar && mode != _Mode.kodeReset,
                  autofill: const [AutofillHints.email]),
              const SizedBox(height: 12),
              if (mode == _Mode.masuk || mode == _Mode.daftar)
                _field(pass, 'Password',
                    icon: Icons.lock_rounded,
                    obscure: !showPass,
                    autofill: [
                      mode == _Mode.daftar
                          ? AutofillHints.newPassword
                          : AutofillHints.password
                    ],
                    suffix: IconButton(
                      onPressed: () => setState(() => showPass = !showPass),
                      icon: Icon(
                          showPass
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          color: C.muted),
                    )),
              if (mode == _Mode.daftar)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                  child: Text('Minimal 8 karakter, kombinasi huruf & angka.',
                      style: T.label(12, color: C.faint)),
                ),
              if (mode == _Mode.kodeDaftar || mode == _Mode.kodeReset)
                _field(code, 'Kode 6 digit',
                    icon: Icons.pin_rounded,
                    type: TextInputType.number,
                    maxLength: 10,
                    digitsOnly: true),
              if (mode == _Mode.kodeReset) ...[
                const SizedBox(height: 12),
                _field(newPass, 'Password baru',
                    icon: Icons.lock_reset_rounded,
                    obscure: !showPass,
                    autofill: const [AutofillHints.newPassword]),
              ],

              if (info != null) _note(info!, C.mint),
              if (error != null) _note(error!, C.coral),

              const SizedBox(height: 22),
              Pressable(
                onTap: busy ? () {} : _submit,
                child: Container(
                  height: 60,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: busy ? C.surface2 : C.lime,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: busy
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.5, color: C.lime))
                      : Text(cta, style: T.display(18, color: Colors.black)),
                ),
              ),
              const SizedBox(height: 16),
              if (mode == _Mode.masuk)
                Center(
                  child: TextButton(
                    onPressed: () => _go(_Mode.lupa),
                    child: Text('Lupa password?', style: T.label(14, color: C.muted)),
                  ),
                ),
              if (mode == _Mode.lupa ||
                  mode == _Mode.kodeDaftar ||
                  mode == _Mode.kodeReset)
                Center(
                  child: TextButton(
                    onPressed: () => _go(_Mode.masuk),
                    child: Text('‹ Kembali ke halaman masuk',
                        style: T.label(14, color: C.muted)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabs() => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
            color: C.surface2, borderRadius: BorderRadius.circular(99)),
        child: Row(children: [
          for (final m in [_Mode.masuk, _Mode.daftar])
            Expanded(
              child: GestureDetector(
                onTap: () => _go(m),
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: mode == m ? C.text : Colors.transparent,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(m == _Mode.masuk ? 'Masuk' : 'Daftar',
                      style: T.label(14,
                          color: mode == m ? Colors.black : C.muted)),
                ),
              ),
            ),
        ]),
      );

  Widget _note(String text, Color c) => Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: c.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16)),
        child: Text(text, style: T.body(13.5, color: c)),
      );

  Widget _field(TextEditingController c, String hint,
          {required IconData icon,
          TextInputType? type,
          bool obscure = false,
          bool enabled = true,
          int? maxLength,
          bool digitsOnly = false,
          TextCapitalization caps = TextCapitalization.none,
          Iterable<String>? autofill,
          Widget? suffix}) =>
      TextField(
        controller: c,
        keyboardType: type,
        obscureText: obscure,
        enabled: enabled && !busy,
        textCapitalization: caps,
        autofillHints: autofill,
        autocorrect: false,
        enableSuggestions: !obscure,
        maxLength: maxLength,
        inputFormatters: digitsOnly ? [FilteringTextInputFormatter.digitsOnly] : null,
        style: T.body(16),
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          counterText: '',
          hintText: hint,
          prefixIcon: Icon(icon, color: C.muted, size: 20),
          suffixIcon: suffix,
        ),
      );
}
