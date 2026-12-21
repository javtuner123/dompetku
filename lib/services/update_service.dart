import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'notification_service.dart';
import '../core/env.dart';

class AppVersion {
  final String name;
  final int code;
  const AppVersion(this.name, this.code);
}

class UpdateInfo {
  final String version;
  final int build;
  final String notes;
  final Uri apkUrl;
  final int size;
  final String? sha256;
  const UpdateInfo({
    required this.version,
    required this.build,
    required this.notes,
    required this.apkUrl,
    required this.size,
    this.sha256,
  });
}

enum InstallResult { started, needsPermission, failed }

/// Update dari dalam aplikasi lewat GitHub Releases.
///
/// Rilis dibuat GitHub Actions dengan tag `build-<versionCode>`, aset
/// `dompetku.apk`, dan baris `sha256: <hex>` di catatan rilis.
/// Keamanan:
/// - Hanya HTTPS & host GitHub; ukuran dibatasi.
/// - SHA-256 dicocokkan dengan catatan rilis.
/// - Android sendiri menolak APK yang tanda tangannya beda dengan versi
///   terpasang, jadi APK palsu tidak bisa menimpa aplikasi.
class UpdateService {
  static const _native = MethodChannel('dompetku/native');
  static const _kChecked = 'update_checked_at';
  static const checkEvery = Duration(hours: 6);
  static const _maxSize = 200 * 1024 * 1024;
  static const _hosts = {
    'github.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
  };

  static Future<AppVersion?> current() async {
    try {
      final m = await _native.invokeMapMethod<String, Object?>('appInfo');
      if (m == null) return null;
      return AppVersion('${m['versionName']}', (m['versionCode'] as num).toInt());
    } catch (_) {
      return null;
    }
  }

  /// Nomor build dari tag "build-42" / "v1.0.0+42".
  static int? buildFromTag(String tag) =>
      int.tryParse(RegExp(r'(\d+)$').firstMatch(tag)?.group(1) ?? '');

  /// Baris sha256 TERAKHIR (ditulis workflow, setelah pesan commit).
  static String? sha256FromNotes(String notes) => RegExp(r'sha256:\s*([0-9a-fA-F]{64})')
      .allMatches(notes)
      .lastOrNull
      ?.group(1)
      ?.toLowerCase();

  static bool trustedUrl(Uri u) => u.scheme == 'https' && _hosts.contains(u.host);

  /// Baca respons API GitHub "releases/latest". Null bila tidak valid.
  static UpdateInfo? parseRelease(Map<String, dynamic> j) {
    final build = buildFromTag('${j['tag_name'] ?? ''}');
    if (build == null || j['draft'] == true || j['prerelease'] == true) return null;
    final assets = j['assets'];
    if (assets is! List) return null;
    final apk = assets.whereType<Map>().where((a) => '${a['name']}'.endsWith('.apk')).firstOrNull;
    if (apk == null) return null;
    final url = Uri.tryParse('${apk['browser_download_url']}');
    if (url == null || !trustedUrl(url)) return null;
    final notes = '${j['body'] ?? ''}';
    final name = '${j['name'] ?? ''}';
    return UpdateInfo(
      version: RegExp(r'\d+\.\d+\.\d+').firstMatch(name)?.group(0) ?? '$build',
      build: build,
      notes: notes
          .split('\n')
          .where((l) => !l.toLowerCase().startsWith('sha256:'))
          .join('\n')
          .trim(),
      apkUrl: url,
      size: (apk['size'] as num?)?.toInt() ?? 0,
      sha256: sha256FromNotes(notes),
    );
  }

  /// Cek rilis terbaru. [force] = abaikan jeda 6 jam (tombol "Cek update").
  static Future<UpdateInfo?> check({bool force = false}) async {
    if (!Env.hasUpdateRepo) return null;
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - (p.getInt(_kChecked) ?? 0) < checkEvery.inMilliseconds) {
      return _cached(p);
    }
    final cur = await current();
    if (cur == null) return null;
    final res = await http.get(
      Uri.https('api.github.com', '/repos/${Env.updateRepo}/releases/latest'),
      headers: {'Accept': 'application/vnd.github+json'},
    ).timeout(const Duration(seconds: 15));
    await p.setInt(_kChecked, now);
    if (res.statusCode != 200) return null;
    final info = parseRelease(jsonDecode(res.body) as Map<String, dynamic>);
    if (info == null || info.build <= cur.code) {
      await p.remove('update_cache');
      return null;
    }
    await p.setString('update_cache', res.body);
    // Notifikasi sekali per versi baru.
    if ((p.getInt('update_notified') ?? 0) < info.build) {
      await p.setInt('update_notified', info.build);
      try {
        await NotificationService.updateAvailable(info.version, info.build);
      } catch (_) {}
    }
    return info;
  }

  static Future<UpdateInfo?> _cached(SharedPreferences p) async {
    final raw = p.getString('update_cache');
    final cur = await current();
    if (raw == null || cur == null) return null;
    try {
      final info = parseRelease(jsonDecode(raw) as Map<String, dynamic>);
      return info != null && info.build > cur.code ? info : null;
    } catch (_) {
      return null;
    }
  }

  /// Unduh APK (dengan progres 0..1). Mengembalikan path file, atau error.
  static Future<String> download(UpdateInfo u, void Function(double) onProgress) async {
    final m = await _native.invokeMapMethod<String, Object?>('appInfo');
    final dir = Directory('${m!['updateDir']}');
    // Bersihkan unduhan lama.
    for (final f in dir.listSync().whereType<File>()) {
      try {
        f.deleteSync();
      } catch (_) {}
    }
    final file = File('${dir.path}/dompetku-${u.build}.apk');
    final client = http.Client();
    try {
      var req = http.Request('GET', u.apkUrl)..followRedirects = false;
      var res = await client.send(req).timeout(const Duration(seconds: 30));
      // Ikuti redirect secara manual agar host tetap diperiksa.
      for (var i = 0; i < 5 && res.isRedirect; i++) {
        final next = u.apkUrl.resolve(res.headers['location'] ?? '');
        if (!trustedUrl(next)) throw const UpdateException('Alamat unduhan tidak dikenal.');
        req = http.Request('GET', next)..followRedirects = false;
        res = await client.send(req).timeout(const Duration(seconds: 30));
      }
      if (res.statusCode != 200) throw UpdateException('Gagal mengunduh (${res.statusCode}).');
      final total = res.contentLength ?? u.size;
      if (total > _maxSize) throw const UpdateException('Ukuran file tidak wajar.');
      final sink = file.openWrite();
      var got = 0;
      try {
        await for (final chunk in res.stream.timeout(const Duration(seconds: 60))) {
          got += chunk.length;
          if (got > _maxSize) throw const UpdateException('Ukuran file tidak wajar.');
          sink.add(chunk);
          if (total > 0) onProgress(got / total);
        }
      } finally {
        await sink.close();
      }
      final hex = (await sha256.bind(file.openRead()).first).toString();
      if (u.sha256 == null || hex != u.sha256) {
        await file.delete();
        throw const UpdateException('File update tidak lolos verifikasi. Coba lagi nanti.');
      }
      return file.path;
    } finally {
      client.close();
    }
  }

  static Future<InstallResult> install(String path) async {
    try {
      final r = await _native.invokeMethod<String>('installApk', path);
      return switch (r) {
        'ok' => InstallResult.started,
        'permission' => InstallResult.needsPermission,
        _ => InstallResult.failed,
      };
    } catch (_) {
      return InstallResult.failed;
    }
  }
}

class UpdateException implements Exception {
  final String message;
  const UpdateException(this.message);
  @override
  String toString() => message;
}
