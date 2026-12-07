import 'package:shared_preferences/shared_preferences.dart';

/// Penyimpanan tag yang diikuti.
///
/// LOGIN DITUNDA (keputusan Fiz 2026-12-07): v0.1.0 memakai
/// [LocalFollowStore] — daftar tag disimpan di HP saja.
/// Nanti saat login ditambahkan, ganti implementasi yang dipakai
/// aplikasi dengan [AccountFollowStore] (kerangka sudah ada di bawah):
/// daftar tag ditarik dari akun Sankaku (field `is_following` di API),
/// bukan dari lokal. Antarmuka [FollowStore] sengaja sama supaya
/// pergantian itu tidak mengubah UI sama sekali.
///
/// Akun Fiz sudah punya beberapa tag yang diikuti — itu yang akan
/// muncul di tab Mengikuti begitu login masuk.
abstract class FollowStore {
  Future<List<String>> load();
  Future<void> follow(String tag);
  Future<void> unfollow(String tag);
  Future<bool> isFollowing(String tag);
}

/// Implementasi lokal (v0.1.0): SharedPreferences, kunci "followed_tags".
class LocalFollowStore implements FollowStore {
  LocalFollowStore(this._prefs);
  final SharedPreferences _prefs;

  static const String key = 'followed_tags';

  static Future<LocalFollowStore> create() async {
    final prefs = await SharedPreferences.getInstance();
    return LocalFollowStore(prefs);
  }

  List<String> _read() {
    final raw = _prefs.getStringList(key) ?? const <String>[];
    return raw.map((t) => normalizeTag(t)).where((t) => t.isNotEmpty).toList();
  }

  @override
  Future<List<String>> load() async => _read();

  @override
  Future<void> follow(String tag) async {
    final clean = normalizeTag(tag);
    if (clean.isEmpty) return;
    final tags = _read();
    if (!tags.contains(clean)) {
      tags.add(clean);
      await _prefs.setStringList(key, tags);
    }
  }

  @override
  Future<void> unfollow(String tag) async {
    final clean = normalizeTag(tag);
    final tags = _read()..remove(clean);
    await _prefs.setStringList(key, tags);
  }

  @override
  Future<bool> isFollowing(String tag) async =>
      _read().contains(normalizeTag(tag));
}

/// Implementasi in-memory untuk test (tanpa plugin).
class InMemoryFollowStore implements FollowStore {
  final _tags = <String>{};

  @override
  Future<List<String>> load() async => _tags.toList()..sort();

  @override
  Future<void> follow(String tag) async {
    final clean = normalizeTag(tag);
    if (clean.isNotEmpty) _tags.add(clean);
  }

  @override
  Future<void> unfollow(String tag) async => _tags.remove(normalizeTag(tag));

  @override
  Future<bool> isFollowing(String tag) async =>
      _tags.contains(normalizeTag(tag));
}

/// Kerangka untuk nanti (saat login ditambahkan).
///
/// Cara kerja yang direncanakan: setelah login, GET post/tag dengan
/// token (field `is_following` di API) untuk memuat daftar tag akun;
/// follow/unfollow memanggil endpoint akun. Kelas ini BELUM dipakai
/// dan sengaja melempar — jangan dipakai sebelum login ada, supaya
/// tidak ada yang mengira fitur akun sudah jalan.
class AccountFollowStore implements FollowStore {
  @override
  Future<List<String>> load() async =>
      throw UnimplementedError('Butuh login Sankaku (ditunda).');

  @override
  Future<void> follow(String tag) async =>
      throw UnimplementedError('Butuh login Sankaku (ditunda).');

  @override
  Future<void> unfollow(String tag) async =>
      throw UnimplementedError('Butuh login Sankaku (ditunda).');

  @override
  Future<bool> isFollowing(String tag) async =>
      throw UnimplementedError('Butuh login Sankaku (ditunda).');
}

/// Normalisasi tag: kecilkan huruf, spasi jadi underscore,
/// buang karakter kosong. "Blue Archive" -> "blue_archive".
String normalizeTag(String tag) {
  return tag.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_');
}
