import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dompetku/services/update_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final sha = 'a' * 64;
  Map<String, dynamic> release({String tag = 'build-42', String url = 'https://github.com/u/r/releases/download/build-42/dompetku.apk'}) => {
        'tag_name': tag,
        'name': 'Dompetku 1.2.0 (build 42)',
        'draft': false,
        'prerelease': false,
        'body': 'Perbaikan shortcut\nsha256: $sha',
        'assets': [
          {'name': 'dompetku.apk', 'browser_download_url': url, 'size': 1000},
        ],
      };

  test('baca rilis GitHub', () {
    final u = UpdateService.parseRelease(release())!;
    expect(u.build, 42);
    expect(u.version, '1.2.0');
    expect(u.sha256, sha);
    expect(u.notes, 'Perbaikan shortcut');
  });

  test('tolak host asing & non-https', () {
    expect(UpdateService.parseRelease(release(url: 'https://evil.com/x.apk')), isNull);
    expect(UpdateService.parseRelease(release(url: 'http://github.com/x.apk')), isNull);
  });

  test('tag tanpa nomor build ditolak', () {
    expect(UpdateService.parseRelease(release(tag: 'latest')), isNull);
    expect(UpdateService.buildFromTag('v1.0.0+17'), 17);
  });

  test('host redirect GitHub dipercaya', () {
    expect(UpdateService.trustedUrl(Uri.parse('https://objects.githubusercontent.com/a')), isTrue);
    expect(UpdateService.trustedUrl(Uri.parse('https://github.com.evil.com/a')), isFalse);
  });

  test('sha256 diambil dari baris terakhir', () {
    final fake = 'b' * 64;
    expect(UpdateService.sha256FromNotes('sha256: $fake\nfix\n\nsha256: $sha'), sha);
  });

  test('update.json: valid dibaca, rusak ditolak', () {
    final sha = 'a' * 64;
    final u = UpdateService.parseManifest(
        {'build': 109, 'version': '1.0.0', 'sha256': sha, 'notes': 'Baru'}, 'x/y')!;
    expect(u.build, 109);
    expect(u.version, '1.0.0');
    expect(u.apkUrl.toString(), 'https://github.com/x/y/releases/download/build-109/dompetku.apk');
    expect(UpdateService.trustedUrl(u.apkUrl), true);
    expect(UpdateService.parseManifest({'build': 109, 'sha256': 'abc'}, 'x/y'), isNull);
    expect(UpdateService.parseManifest('x', 'x/y'), isNull);
  });

  group('unduhan', () {
    final messenger = TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger;
    const channel = MethodChannel('dompetku/native');
    final bytes = List.generate(1000, (i) => i % 256);
    late Directory dir;
    late List<String> calls;
    late List<Map<String, Object?>> states;
    late List<int> served;

    UpdateInfo info() => UpdateInfo(
        version: '1.0.0',
        build: 120,
        notes: '',
        apkUrl: Uri.parse('https://github.com/x/y/releases/download/build-120/dompetku.apk'),
        size: 0,
        sha256: sha256.convert(bytes).toString());

    setUp(() {
      UpdateService.poll = Duration.zero;
      UpdateService.retryWait = Duration.zero;
      UpdateService.stall = const Duration(seconds: 20);
      dir = Directory.systemTemp.createTempSync('upd');
      calls = [];
      served = bytes;
      messenger.setMockMethodCallHandler(channel, (c) async {
        calls.add(c.method);
        switch (c.method) {
          case 'appInfo':
            return {'updateDir': dir.path};
          case 'updateStart':
            states = [
              {'state': 'running', 'got': 500, 'total': 1000},
              {'state': 'waiting', 'got': 500, 'total': 1000},
              {'state': 'done', 'got': 1000, 'total': 1000},
            ];
            return true;
          case 'updateStatus':
            return states.length > 1 ? states.removeAt(0) : states.first;
          case 'updateTake':
            final f = File('${dir.path}/dompetku-120.apk')..writeAsBytesSync(served);
            return f.path;
          case 'updateClear':
            states = [
              {'state': 'none'},
            ];
            return true;
        }
        return null;
      });
      states = [
        {'state': 'none'},
      ];
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      dir.deleteSync(recursive: true);
    });

    test('selesai, lalu tidak diunduh ulang', () async {
      final seen = <double?>[];
      await UpdateService.download(info(), seen.add);
      expect(seen, [0.5, null]);
      calls.clear();
      expect(await UpdateService.download(info(), (_) {}), endsWith('dompetku-120.apk'));
      expect(calls, isNot(contains('updateStart')));
    });

    test('dilanjutkan bila aplikasi sempat ditutup', () async {
      states = [
        {'state': 'running', 'got': 700, 'total': 1000},
        {'state': 'running', 'got': 800, 'total': 1000},
        {'state': 'done', 'got': 1000, 'total': 1000},
      ];
      await UpdateService.download(info(), (_) {});
      expect(calls, isNot(contains('updateStart')));
      expect(await UpdateService.ready(info()), isNotNull);
    });

    /// Server contoh: [cut] = jumlah byte sebelum sambungan pertama putus.
    List<String?> serve({int? cut, bool offline = false}) {
      final ranges = <String?>[];
      var first = true;
      UpdateService.newClient = () => MockClient.streaming((req, _) async {
            if (offline) throw const SocketException('x');
            final r = req.headers['Range'];
            ranges.add(r);
            final from = r == null ? 0 : int.parse(RegExp(r'\d+').firstMatch(r)![0]!);
            final end = first && cut != null ? cut : bytes.length;
            first = false;
            return http.StreamedResponse(
                Stream.value(bytes.sublist(from, end)), from == 0 ? 200 : 206,
                contentLength: bytes.length - from);
          });
      addTearDown(() => UpdateService.newClient = http.Client.new);
      return ranges;
    }

    final stuck = [
      {'state': 'waiting', 'got': 580, 'total': 1000},
    ];

    test('unduhan Android macet: diambil alih, putus pun dilanjutkan', () async {
      states = [...stuck];
      UpdateService.stall = Duration.zero;
      final ranges = serve(cut: 400);
      var here = false;
      final path = await UpdateService.download(info(), (_) {}, onHere: () => here = true);
      expect(File(path).readAsBytesSync(), bytes);
      expect(ranges, [null, 'bytes=400-']);
      expect(here, true);
      expect(calls, contains('updateClear'));
    });

    test('memang tidak ada internet: unduhan Android tidak dibuang', () async {
      states = [
        for (var i = 0; i < 6; i++) ...stuck,
        {'state': 'done', 'got': 1000, 'total': 1000},
      ];
      UpdateService.stall = Duration.zero;
      serve(offline: true);
      await UpdateService.download(info(), (_) {});
      expect(calls.indexOf('updateClear'), greaterThan(calls.indexOf('updateTake')));
    });

    test('tidak diambil alih selagi aplikasinya tidak dibuka', () async {
      states = [
        for (var i = 0; i < 6; i++) ...stuck,
        {'state': 'done', 'got': 1000, 'total': 1000},
      ];
      UpdateService.stall = Duration.zero;
      final ranges = serve();
      await UpdateService.download(info(), (_) {}, foreground: () => false);
      expect(ranges, isEmpty);
    });

    test('sisa unduhan sendiri dilanjutkan setelah aplikasi dibuka lagi', () async {
      File('${dir.path}/dompetku-120.apk.part').writeAsBytesSync(bytes.sublist(0, 300));
      final ranges = serve();
      await UpdateService.download(info(), (_) {});
      expect(ranges, ['bytes=300-']);
      expect(calls, isNot(contains('updateStart')));
      expect(dir.listSync().length, 1);
    });

    test('pengunduh Android gagal: langsung diunduh sendiri', () async {
      states = [
        {'state': 'running', 'got': 1, 'total': 1000},
        {'state': 'failed', 'got': 1, 'total': 1000},
      ];
      serve();
      expect(await UpdateService.download(info(), (_) {}), endsWith('dompetku-120.apk'));
    });

    test('berkas yang isinya beda ditolak dan dihapus', () async {
      served = [1, 2, 3];
      await expectLater(UpdateService.download(info(), (_) {}),
          throwsA(isA<UpdateException>()));
      expect(dir.listSync(), isEmpty);
      expect(await UpdateService.ready(info()), isNull);
    });
  });
}
