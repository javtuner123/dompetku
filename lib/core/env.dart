import 'dart:convert';

/// Konfigurasi Supabase diisi saat build:
///   flutter run --dart-define-from-file=env.json
/// Lihat env.example.json. Jika kosong, aplikasi tetap jalan 100% offline.
class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Repo GitHub tempat rilis APK, mis. "namakamu/dompetku". Kosong = cek
  /// update dimatikan.
  static const updateRepo = String.fromEnvironment('UPDATE_REPO');
  static bool get hasUpdateRepo =>
      RegExp(r'^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$').hasMatch(updateRepo);

  static bool get hasSupabase => configError == null && supabaseUrl.isNotEmpty;

  /// Pengaman: tolak konfigurasi berbahaya agar tidak ikut ter-build ke APK.
  /// - URL wajib HTTPS (data keuangan tidak boleh lewat koneksi polos).
  /// - Kunci wajib "anon"/"publishable". Kunci service_role/secret melewati
  ///   Row Level Security dan TIDAK BOLEH ada di aplikasi.
  static String? get configError {
    if (supabaseUrl.isEmpty && supabaseAnonKey.isEmpty) return 'not-configured';
    if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
      return 'SUPABASE_URL dan SUPABASE_ANON_KEY harus diisi keduanya.';
    }
    final uri = Uri.tryParse(supabaseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return 'SUPABASE_URL harus diawali https://';
    }
    if (supabaseAnonKey.startsWith('sb_secret_')) {
      return 'Yang dipakai adalah SECRET key. Ganti dengan publishable/anon key.';
    }
    if (_jwtRole(supabaseAnonKey) == 'service_role') {
      return 'Yang dipakai adalah service_role key. Ganti dengan anon key.';
    }
    return null;
  }

  static String? _jwtRole(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final payload =
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      return (jsonDecode(payload) as Map<String, dynamic>)['role'] as String?;
    } catch (_) {
      return null;
    }
  }
}
