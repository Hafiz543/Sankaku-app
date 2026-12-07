import 'package:flutter_test/flutter_test.dart';
import 'package:sankaku_app/services/update_checker.dart';

void main() {
  test('AppVersion parse + compare', () {
    expect(AppVersion.parse('v0.1.0').toString(), '0.1.0');
    expect(AppVersion.parse('0.2'), AppVersion(0, 2, 0));
    expect(AppVersion(0, 1, 0) < AppVersion(0, 2, 0), isTrue);
    expect(AppVersion(0, 1, 0).withBuild(2) > AppVersion(0, 1, 0).withBuild(1),
        isTrue);
    expect(AppVersion(1, 0, 0) == AppVersion.parse('1.0.0'), isTrue);
  });

  test('update tersedia dari version.json', () async {
    final checker = UpdateChecker(fetchJson: (url) async {
      expect(url, contains('version.json'));
      return {
        'version': '0.3.0',
        'build': 3,
        'changelog': 'Fitur baru.',
      };
    });
    final result = await checker.check();
    expect(result.status, UpdateCheckStatus.available);
    expect(result.hasUpdate, isTrue);
    expect(result.latestVersion.toString(), '0.3.0');
    expect(result.changelog, 'Fitur baru.');
  });

  test('sudah terbaru dari version.json', () async {
    final checker = UpdateChecker(fetchJson: (_) async {
      return {'version': '0.1.0', 'build': 1};
    });
    final result = await checker.check();
    expect(result.status, UpdateCheckStatus.upToDate);
    expect(result.hasUpdate, isFalse);
  });

  test('version.json 404 -> fallback ke Releases API', () async {
    final checker = UpdateChecker(fetchJson: (url) async {
      if (url.contains('version.json')) throw const UpdateNotFound();
      return {
        'tag_name': 'v0.3.0',
        'html_url': 'https://github.com/Hafiz543/sankaku-app/releases/tag/v0.3.0',
        'body': 'Rilis baru.',
      };
    });
    final result = await checker.check();
    expect(result.status, UpdateCheckStatus.available);
    expect(result.latestVersion.toString(), '0.3.0');
    expect(result.downloadUrl, contains('releases/tag/v0.3.0'));
  });

  test('kedua sumber gagal -> cannotCheck, bukan klaim update', () async {
    final checker = UpdateChecker(fetchJson: (_) async {
      throw Exception('tidak ada internet');
    });
    final result = await checker.check();
    expect(result.status, UpdateCheckStatus.cannotCheck);
    expect(result.hasUpdate, isFalse);
    expect(result.message, isNotEmpty);
  });
}
