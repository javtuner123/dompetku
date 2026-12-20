import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';

enum LockResult { ok, cancelled, noScreenLock, lockedOut, error }

/// Kunci aplikasi memakai sidik jari / wajah / PIN-pola layar HP.
/// Tidak ada PIN terpisah yang perlu diingat atau bisa bocor.
class LockService {
  static final _auth = LocalAuthentication();
  static const _native = MethodChannel('dompetku/native');

  static Future<bool> available() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (e) {
      debugPrint('lock available: $e');
      return false;
    }
  }

  static Future<LockResult> authenticate(String reason) async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false, // PIN/pola HP boleh sebagai cadangan
        persistAcrossBackgrounding: true,
        authMessages: const [
          AndroidAuthMessages(
            signInTitle: 'Buka Dompetku',
            signInHint: 'Sentuh sensor sidik jari',
            cancelButton: 'Batal',
          ),
        ],
      );
      return ok ? LockResult.ok : LockResult.cancelled;
    } on LocalAuthException catch (e) {
      debugPrint('lock: ${e.code}');
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.authInProgress ||
        LocalAuthExceptionCode.userRequestedFallback =>
          LockResult.cancelled,
        LocalAuthExceptionCode.noCredentialsSet => LockResult.noScreenLock,
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout =>
          LockResult.lockedOut,
        _ => LockResult.error,
      };
    } catch (e) {
      debugPrint('lock: $e');
      return LockResult.error;
    }
  }

  static String message(LockResult r) => switch (r) {
        LockResult.ok => '',
        LockResult.cancelled => 'Dibatalkan. Ketuk "Buka kunci" untuk mencoba lagi.',
        LockResult.noScreenLock =>
          'Kunci layar HP belum aktif. Atur PIN/pola/sidik jari di Pengaturan HP dulu.',
        LockResult.lockedOut =>
          'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
        LockResult.error => 'Gagal memverifikasi. Coba lagi.',
      };

  /// Sembunyikan isi aplikasi di layar recent apps & blok screenshot.
  static Future<void> setSecureScreen(bool on) async {
    try {
      await _native.invokeMethod('setSecure', on);
    } catch (e) {
      debugPrint('secure screen: $e');
    }
  }
}
