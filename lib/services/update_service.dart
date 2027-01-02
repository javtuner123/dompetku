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
  ///
  /// Utama: aset `update.json` lewat github.com (tidak kena batas 60
  /// permintaan/jam API GitHub yang dihitung per jaringan). Cadangan: API.
  static Future<UpdateInfo?> check({bool force = false}) async {
    if (!Env.hasUpdateRepo) return null;
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - (p.getInt(_kChecked) ?? 0) < checkEvery.inMilliseconds) {
      return _cached(p);
    }
    final cur = await current();
    if (cur == null) return null;
    String? raw;
    UpdateInfo? info;
    final manifest = await _getTrusted(Uri.https(
        'github.com', '/${Env.updateRepo}/releases/latest/download/update.json'));
    if (manifest != null) {
      info = parseManifest(jsonDecode(manifest), Env.updateRepo);
      if (info != null) raw = jsonEncode({'manifest': jsonDecode(manifest)});
    }
    if (info == null) {
      final res = await http.get(
        Uri.https('api.github.com', '/repos/${Env.updateRepo}/releases/latest'),
        headers: {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 15));
      // Gagal (mis. batas API): jangan tunda 6 jam, coba lagi saat dibuka.
      if (res.statusCode != 200) return _cached(p);
      info = parseRelease(jsonDecode(res.body) as Map<String, dynamic>);
      raw = res.body;
    }
    await p.setInt(_kChecked, now);
    if (info == null || info.build <= cur.code) {
      await p.remove('update_cache');
      return null;
    }
    await p.setString('update_cache', raw!);
    // Notifikasi sekali per versi baru.
    if ((p.getInt('update_notified') ?? 0) < info.build) {
      await p.setInt('update_notified', info.build);
      try {
        await NotificationService.updateAvailable(info.version, info.build);
      } catch (_) {}
    }
    return info;
  }

  /// Baca `update.json` dari rilis. Null bila tidak valid.
  static UpdateInfo? parseManifest(Object? j, String repo) {
    if (j is! Map) return null;
    final build = j['build'];
    final sha = '${j['sha256'] ?? ''}'.toLowerCase();
    if (build is! num || !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) return null;
    final version = '${j['version'] ?? ''}';
    return UpdateInfo(
      version: RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version) ? version : '${build.toInt()}',
      build: build.toInt(),
      notes: '${j['notes'] ?? ''}'.trim(),
      apkUrl: Uri.https('github.com', '/$repo/releases/download/build-${build.toInt()}/dompetku.apk'),
      size: 0,
      sha256: sha,
    );
  }

  /// GET kecil (maks. 64 KB) dengan redirect manual ke host tepercaya saja.
  static Future<String?> _getTrusted(Uri url) async {
    final client = http.Client();
    try {
      var u = url;
      for (var i = 0; i < 5; i++) {
        final req = http.Request('GET', u)..followRedirects = false;
        final res = await client.send(req).timeout(const Duration(seconds: 15));
        if (res.isRedirect) {
          final next = u.resolve(res.headers['location'] ?? '');
          if (!trustedUrl(next)) return null;
          u = next;
          continue;
        }
        if (res.statusCode != 200) return null;
        final bytes = <int>[];
        await for (final c in res.stream.timeout(const Duration(seconds: 15))) {
          bytes.addAll(c);
          if (bytes.length > 64 * 1024) return null;
        }
        return utf8.decode(bytes);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  static Future<UpdateInfo?> _cached(SharedPreferences p) async {
    final raw = p.getString('update_cache');
    final cur = await current();
    if (raw == null || cur == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final info = j.containsKey('manifest')
          ? parseManifest(j['manifest'], Env.updateRepo)
          : parseRelease(j);
      return info != null && info.build > cur.code ? info : null;
    } catch (_) {
      return null;
    }
  }

  /// Jeda antar pengecekan kemajuan unduhan.
  static Duration poll = const Duration(milliseconds: 500);

  /// Unduhan Android tidak maju selama ini: Dompetku mengunduh sendiri.
  static Duration stall = const Duration(seconds: 20);
  static Duration retryWait = const Duration(seconds: 2);
  static http.Client Function() newClient = http.Client.new;

  static Future<Map<String, Object?>> _status(int build) async =>
      await _native.invokeMapMethod<String, Object?>('updateStatus', build) ??
      const {'state': 'none'};

  static Future<File> _file(UpdateInfo u) async {
    final m = await _native.invokeMapMethod<String, Object?>('appInfo');
    return File('${m!['updateDir']}/dompetku-${u.build}.apk');
  }

  static Future<bool> _verified(File f, UpdateInfo u) async =>
      u.sha256 != null &&
      (await sha256.bind(f.openRead()).first).toString() == u.sha256;

  /// APK versi ini sudah diunduh dan lolos pemeriksaan, tinggal dipasang.
  static Future<String?> ready(UpdateInfo u) async {
    try {
      final f = await _file(u);
      return await f.exists() && await _verified(f, u) ? f.path : null;
    } catch (_) {
      return null;
    }
  }

  /// Ada unduhan versi ini yang berjalan atau selesai selagi aplikasi ditutup.
  static Future<bool> pending(UpdateInfo u) async {
    try {
      return const {'running', 'waiting', 'done'}
          .contains((await _status(u.build))['state']);
    } catch (_) {
      return false;
    }
  }

  /// Hapus sisa unduhan setelah versinya terpasang.
  static Future<void> cleanUp() async {
    try {
      await _native.invokeMethod('updateClear');
      final m = await _native.invokeMapMethod<String, Object?>('appInfo');
      await for (final f in Directory('${m!['updateDir']}').list()) {
        if (f is File) await f.delete();
      }
    } catch (_) {
      // tidak penting: dicoba lagi lain kali
    }
  }

  /// Unduh APK, atau lanjutkan unduhan yang sudah berjalan. Kemajuannya 0..1,
  /// atau null selagi tertahan. Mengembalikan path file, atau error.
  ///
  /// Pengunduh Android bisa macet walau internetnya ada (penghemat baterai,
  /// pembatasan data latar). Bila tidak maju selama [stall] dan aplikasinya
  /// sedang dibuka ([foreground]), unduhannya diambil alih; [onHere] memberi
  /// tahu bahwa aplikasinya sebaiknya tetap terbuka.
  static Future<String> download(UpdateInfo u, void Function(double?) onProgress,
      {bool Function()? foreground, void Function()? onHere}) async {
    final have = await ready(u);
    if (have != null) return have;
    Future<String> here({bool taking = false}) async {
      try {
        return await _downloadHere(u, onProgress, onStart: () async {
          if (taking) await _native.invokeMethod('updateClear');
          taking = false;
          onHere?.call();
        });
      } on _NotStarted {
        if (taking) rethrow;
        throw const UpdateException('Unduhan gagal. Periksa internet lalu coba lagi.');
      }
    }

    if (!await pending(u)) {
      // Sudah pernah diambil alih: lanjutkan sisanya, jangan dari nol.
      if (await (await _partFile(u)).exists()) return here();
      bool started;
      try {
        started = await _native.invokeMethod<bool>('updateStart',
                {'build': u.build, 'url': u.apkUrl.toString()}) ??
            false;
      } catch (_) {
        started = false;
      }
      if (!started) return here();
    }
    num last = -1;
    final idle = Stopwatch()..start();
    while (true) {
      final s = await _status(u.build);
      final got = (s['got'] as num?) ?? 0, total = (s['total'] as num?) ?? 0;
      if (total > _maxSize || got > _maxSize) {
        await cleanUp();
        throw const UpdateException('Ukuran file tidak wajar.');
      }
      if (got != last || !(foreground?.call() ?? true)) {
        last = got;
        idle.reset();
      } else if (idle.elapsed >= stall && s['state'] != 'done') {
        try {
          return await here(taking: true);
        } on _NotStarted {
          idle.reset(); // memang tidak ada internet: biarkan Android menunggu
        }
      }
      switch (s['state']) {
        case 'done':
          final path = await _native.invokeMethod<String>('updateTake', u.build);
          final ok = path != null && await _verified(File(path), u);
          await _native.invokeMethod('updateClear');
          if (ok) return path;
          if (path != null) await File(path).delete();
          throw const UpdateException(
              'File update tidak lolos verifikasi. Coba lagi nanti.');
        case 'running':
          onProgress(total > 0 ? (got / total).clamp(0, 1).toDouble() : 0);
        case 'waiting':
          onProgress(null);
        case 'none':
          throw const UpdateException('Unduhan dibatalkan.');
        default:
          await _native.invokeMethod('updateClear');
          return here();
      }
      await Future<void>.delayed(poll);
    }
  }

  static Future<File> _partFile(UpdateInfo u) async =>
      File('${(await _file(u)).path}.part');

  /// Buka unduhan mulai dari byte [from]; redirect hanya ke host tepercaya.
  static Future<http.StreamedResponse> _open(
      http.Client client, Uri url, int from) async {
    var u = url;
    for (var i = 0; i < 6; i++) {
      final req = http.Request('GET', u)..followRedirects = false;
      if (from > 0) req.headers['Range'] = 'bytes=$from-';
      final res = await client.send(req).timeout(const Duration(seconds: 20));
      if (!res.isRedirect) return res;
      u = u.resolve(res.headers['location'] ?? '');
      if (!trustedUrl(u)) throw const UpdateException('Alamat unduhan tidak dikenal.');
    }
    throw const UpdateException('Alamat unduhan tidak dikenal.');
  }

  /// Unduh di dalam aplikasi: dipakai bila pengunduh bawaan Android macet atau
  /// tidak ada. Bagian yang sudah terunduh disimpan, jadi bisa dilanjutkan
  /// setelah internet putus atau aplikasinya ditutup.
  ///
  /// [onStart] dipanggil setelah server menjawab. Belum menjawab sama sekali:
  /// [_NotStarted], supaya unduhan Android yang tertahan tidak dibuang percuma.
  static Future<String> _downloadHere(UpdateInfo u, void Function(double?) onProgress,
      {Future<void> Function()? onStart}) async {
    final file = await _file(u), part = await _partFile(u);
    await part.parent.create(recursive: true);
    // Bersihkan unduhan versi lama.
    for (final f in part.parent.listSync().whereType<File>()) {
      if (f.path.split(RegExp(r'[/\\]')).last ==
          part.path.split(RegExp(r'[/\\]')).last) {
        continue;
      }
      try {
        f.deleteSync();
      } catch (_) {}
    }
    final client = newClient();
    var started = false;
    var fails = 0;
    try {
      while (true) {
        var got = await part.exists() ? await part.length() : 0;
        final before = got;
        try {
          final res = await _open(client, u.apkUrl, got);
          if (res.statusCode == 416) {
            // Sudah lengkap, atau sisa unduhannya tidak cocok lagi.
            if (!await _verified(part, u)) {
              await part.delete();
              throw const HttpException('416');
            }
          } else if (res.statusCode == 200 || res.statusCode == 206) {
            if (res.statusCode == 200) got = 0; // server mengirim dari awal
            final total = got + (res.contentLength ?? 0);
            if (total > _maxSize) throw const UpdateException('Ukuran file tidak wajar.');
            if (!started) await onStart?.call();
            started = true;
            final sink =
                part.openWrite(mode: got == 0 ? FileMode.write : FileMode.append);
            try {
              await for (final chunk in res.stream.timeout(const Duration(seconds: 30))) {
                got += chunk.length;
                if (got > _maxSize) throw const UpdateException('Ukuran file tidak wajar.');
                sink.add(chunk);
                if (total >= got) onProgress(got / total);
              }
            } finally {
              await sink.close();
            }
            if (got < total) throw const HttpException('terputus');
          } else if (res.statusCode >= 500 || res.statusCode == 429) {
            throw HttpException('${res.statusCode}');
          } else {
            throw UpdateException('Gagal mengunduh (${res.statusCode}).');
          }
          if (!await _verified(part, u)) {
            await part.delete();
            throw const UpdateException(
                'File update tidak lolos verifikasi. Coba lagi nanti.');
          }
          await onStart?.call();
          await part.rename(file.path);
          return file.path;
        } on UpdateException {
          rethrow;
        } on FileSystemException {
          throw const UpdateException(
              'File tidak bisa disimpan. Cek sisa penyimpanan HP.');
        } catch (_) {
          if (!started) throw const _NotStarted();
          final now = await part.exists() ? await part.length() : 0;
          fails = now > before ? 1 : fails + 1;
          if (fails > 4) {
            throw const UpdateException(
                'Internet terputus. Ketuk Perbarui untuk melanjutkan unduhan.');
          }
          onProgress(null);
          await Future<void>.delayed(retryWait * fails);
        }
      }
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

/// Server belum menjawab sama sekali.
class _NotStarted implements Exception {
  const _NotStarted();
}

class UpdateException implements Exception {
  final String message;
  const UpdateException(this.message);
  @override
  String toString() => message;
}
