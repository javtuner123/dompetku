import 'package:flutter/services.dart';

/// Input suara memakai pengenal suara bawaan Android (Google), bahasa
/// Indonesia. Audio diproses oleh layanan suara HP, bukan oleh Dompetku.
class VoiceService {
  static const _native = MethodChannel('dompetku/native');

  /// Teks yang diucapkan; null bila dibatalkan. Melempar
  /// [VoiceUnavailable] bila HP tidak punya layanan pengenal suara.
  static Future<String?> listen() async {
    try {
      final t = await _native.invokeMethod<String>('listen');
      final s = t?.trim();
      return (s == null || s.isEmpty)
          ? null
          : (s.length > 200 ? s.substring(0, 200) : s);
    } on PlatformException catch (e) {
      if (e.code == 'unavailable') throw const VoiceUnavailable();
      rethrow;
    } on MissingPluginException {
      throw const VoiceUnavailable();
    }
  }
}

class VoiceUnavailable implements Exception {
  const VoiceUnavailable();
}
