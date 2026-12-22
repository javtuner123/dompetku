import 'package:flutter/services.dart';

/// Input suara bahasa Indonesia lewat layar "Bicara sekarang" (VoiceActivity.kt).
/// Mendahulukan mesin suara di dalam HP; internet hanya bila user setuju.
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

  /// Buka pengaturan input suara HP (tempat mengunduh bahasa offline).
  static Future<bool> openSettings() async {
    try {
      return await _native.invokeMethod<bool>('voiceSettings') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

class VoiceUnavailable implements Exception {
  const VoiceUnavailable();
}
