import 'dart:convert';

import 'package:http/http.dart' as http;

/// Versi aplikasi saat ini.
///
/// HARUS sama dengan `version:` di pubspec.yaml (0.2.0+2).
/// Kalau pubspec di-bump, ubah juga dua konstanta ini.
const String kAppVersion = '0.2.0';
const int kAppBuildNumber = 2;

/// Repo GitHub yang disarankan untuk aplikasi ini.
/// Fiz perlu membuat repo ini (lihat README) dan mengunggah
/// version.json + workflow build di sana.
const String kUpdateRepo = 'Hafiz543/sankaku-app';

/// Versi semantik x.y.z (+ build). Parsing toleran: "v0.1.0", "0.1.0".
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch, [this.build = 0]);

  factory AppVersion.parse(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^v'), '');
    final parts = cleaned.split('.');
    int at(int i) {
      if (i >= parts.length) return 0;
      return int.tryParse(parts[i].replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    }

    return AppVersion(at(0), at(1), at(2));
  }

  final int major;
  final int minor;
  final int patch;
  final int build;

  AppVersion withBuild(int build) => AppVersion(major, minor, patch, build);

  @override
  int compareTo(AppVersion other) {
    for (final pair in [
      (major, other.major),
      (minor, other.minor),
      (patch, other.patch),
      (build, other.build),
    ]) {
      if (pair.$1 != pair.$2) return pair.$1.compareTo(pair.$2);
    }
    return 0;
  }

  bool operator >(AppVersion other) => compareTo(other) > 0;
  bool operator <(AppVersion other) => compareTo(other) < 0;
  bool operator >=(AppVersion other) => compareTo(other) >= 0;
  bool operator <=(AppVersion other) => compareTo(other) <= 0;

  @override
  bool operator ==(Object other) =>
      other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch, build);

  @override
  String toString() => '$major.$minor.$patch';
}

enum UpdateCheckStatus { upToDate, available, cannotCheck }

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    this.latestVersion,
    this.changelog,
    this.downloadUrl,
    this.message = '',
  });

  final UpdateCheckStatus status;
  final AppVersion? latestVersion;
  final String? changelog;
  final String? downloadUrl;
  final String message;

  bool get hasUpdate => status == UpdateCheckStatus.available;
}

typedef FetchJson = Future<Map<String, dynamic>> Function(String url);

Future<Map<String, dynamic>> _defaultFetchJson(String url) async {
  final res = await http
      .get(Uri.parse(url), headers: const {'Accept': 'application/json'})
      .timeout(const Duration(seconds: 10));
  if (res.statusCode == 404) throw const UpdateNotFound();
  if (res.statusCode != 200) {
    throw http.ClientException('HTTP ${res.statusCode}', Uri.parse(url));
  }
  final decoded = jsonDecode(res.body);
  if (decoded is Map<String, dynamic>) return decoded;
  throw const FormatException('Respons bukan JSON object');
}

class UpdateNotFound implements Exception {
  const UpdateNotFound();
}

/// Cek pembaruan dari GitHub, pola yang sama seperti Suara ASMR:
/// 1. `version.json` di root repo (raw.githubusercontent)
/// 2. GitHub Releases API (`/releases/latest`) sebagai fallback.
///
/// TIDAK ADA token GitHub yang disematkan di APK. Cek ini tidak
/// pernah crash dan tidak pernah mengklaim ada update saat cek gagal.
///
/// Catatan kunci release: supaya update bisa install di atas versi
/// lama tanpa uninstall, SEMUA build release harus ditandatangani
/// dengan keystore yang SAMA (lihat README + build.gradle.kts).
/// Kalau kunci beda, Android menolak install ("nabrak") dan user
/// harus uninstall dulu (data ikut hilang).
class UpdateChecker {
  UpdateChecker({FetchJson? fetchJson})
      : _fetchJson = fetchJson ?? _defaultFetchJson;

  final FetchJson _fetchJson;

  static String get versionJsonUrl =>
      'https://raw.githubusercontent.com/$kUpdateRepo/main/version.json';
  static String get releasesApiUrl =>
      'https://api.github.com/repos/$kUpdateRepo/releases/latest';
  static String get releasesPageUrl => 'https://github.com/$kUpdateRepo/releases';

  Future<UpdateCheckResult> check({
    String currentVersion = kAppVersion,
    int currentBuild = kAppBuildNumber,
  }) async {
    final current = AppVersion.parse(currentVersion).withBuild(currentBuild);

    final versionJsonResult = await _tryVersionJson(current);
    if (versionJsonResult != null) return versionJsonResult;

    try {
      final json = await _fetchJson(releasesApiUrl);
      final parsed = _fromReleaseJson(json);
      if (parsed != null) return _compare(current, parsed);
      return const UpdateCheckResult(
        status: UpdateCheckStatus.cannotCheck,
        message: 'Respons GitHub Releases tidak berisi tag versi.',
      );
    } on UpdateNotFound {
      return const UpdateCheckResult(
        status: UpdateCheckStatus.cannotCheck,
        message:
            'Tidak bisa mengecek: version.json belum ada di repo. '
            'Buat repo $kUpdateRepo dan unggah version.json dulu.',
      );
    } catch (e) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.cannotCheck,
        message: 'Tidak bisa mengecek pembaruan: $e',
      );
    }
  }

  Future<UpdateCheckResult?> _tryVersionJson(AppVersion current) async {
    try {
      final json = await _fetchJson(versionJsonUrl);
      final parsed = _fromVersionJson(json);
      if (parsed != null) return _compare(current, parsed);
      return const UpdateCheckResult(
        status: UpdateCheckStatus.cannotCheck,
        message: 'File version.json di repo tidak berisi versi yang valid.',
      );
    } on UpdateNotFound {
      return null;
    } catch (e) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.cannotCheck,
        message: 'Tidak bisa mengecek pembaruan: $e',
      );
    }
  }

  UpdateCheckResult _compare(AppVersion current, _LatestInfo latest) {
    if (latest.version > current) {
      final v = latest.version;
      return UpdateCheckResult(
        status: UpdateCheckStatus.available,
        latestVersion: v,
        changelog: latest.changelog,
        downloadUrl: latest.downloadUrl ?? releasesPageUrl,
        message: 'Ada pembaruan: versi $v+${v.build}.',
      );
    }
    return UpdateCheckResult(
      status: UpdateCheckStatus.upToDate,
      latestVersion: latest.version,
      message: 'Sudah versi terbaru ($current+${current.build}).',
    );
  }

  _LatestInfo? _fromVersionJson(Map<String, dynamic> json) {
    final raw = json['version'];
    if (raw is! String || raw.trim().isEmpty) return null;
    var version = AppVersion.parse(raw);
    final build = json['build'];
    if (build is int) version = version.withBuild(build);
    final changelog = json['changelog'];
    return _LatestInfo(
      version: version,
      changelog: changelog is String ? changelog : null,
      downloadUrl: releasesPageUrl,
    );
  }

  _LatestInfo? _fromReleaseJson(Map<String, dynamic> json) {
    final tag = json['tag_name'];
    if (tag is! String || tag.trim().isEmpty) return null;
    final version = AppVersion.parse(tag);
    final htmlUrl = json['html_url'];
    final body = json['body'];
    return _LatestInfo(
      version: version,
      changelog: body is String && body.trim().isNotEmpty ? body : null,
      downloadUrl: htmlUrl is String ? htmlUrl : releasesPageUrl,
    );
  }
}

class _LatestInfo {
  _LatestInfo({required this.version, this.changelog, this.downloadUrl});
  final AppVersion version;
  final String? changelog;
  final String? downloadUrl;
}
