import 'package:dompetku/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
