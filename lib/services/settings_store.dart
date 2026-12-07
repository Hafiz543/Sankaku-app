import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'post_filter.dart';

/// Kolom grid: 2 sampai 6 (default 2, sama seperti APK ori).
/// Nilai di luar rentang dijepit — jangan pernah crash karena setelan.
int clampGridColumns(int value) => value.clamp(2, 6);

/// Filter rating: "semua", "s" (Aman), "q", "e".
/// Default "s" (Aman), sama seperti web v1.
const List<String> kRatingFilters = ['semua', 's', 'q', 'e'];

String ratingFilterLabel(String filter) {
  switch (filter) {
    case 's':
      return 'Aman';
    case 'q':
      return 'Questionable';
    case 'e':
      return 'Explicit';
    default:
      return 'Semua';
  }
}

/// Setelan aplikasi yang disimpan di HP.
class AppSettings {
  AppSettings(this._prefs);
  final SharedPreferences _prefs;

  static const String _columnsKey = 'grid_columns';
  static const String _ratingKey = 'rating_filter';
  static const String _proxyKey = 'proxy_url';
  static const String _filterKey = 'post_filter_json';

  static Future<AppSettings> create() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(prefs);
  }

  int get gridColumns => clampGridColumns(_prefs.getInt(_columnsKey) ?? 2);

  Future<void> setGridColumns(int value) =>
      _prefs.setInt(_columnsKey, clampGridColumns(value));

  String get ratingFilter {
    final v = _prefs.getString(_ratingKey) ?? 's';
    return kRatingFilters.contains(v) ? v : 's';
  }

  Future<void> setRatingFilter(String value) async {
    if (kRatingFilters.contains(value)) {
      await _prefs.setString(_ratingKey, value);
    }
  }

  /// URL proxy Cloudflare Worker (lihat proxy/worker.js).
  /// Kosong = tidak pakai proxy, API + media langsung.
  /// Kalau diisi, API dan media dilewatkan Worker itu sebagai
  /// fallback terakhir saat host langsung tidak bisa dijangkau
  /// (kasus HP Fiz: DNS sankakuapi.com ke-blok ISP walau VPN nyala).
  /// Nilai disimpan sudah dinormalisasi (tanpa garis miring akhir).
  String get proxyUrl => _prefs.getString(_proxyKey) ?? '';

  Future<void> setProxyUrl(String value) =>
      _prefs.setString(_proxyKey, SankakuApi.normalizeProxyUrl(value));

  /// Panel Filter (lihat PostFilter): disimpan sebagai satu JSON
  /// string. Nilai rusak / tidak dikenal diabaikan dan kembali
  /// ke default — setelan tidak boleh membuat aplikasi crash.
  PostFilter get postFilter {
    final raw = _prefs.getString(_filterKey);
    if (raw == null || raw.isEmpty) return const PostFilter();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return PostFilter.fromJson(decoded);
      }
    } catch (_) {
      // Abaikan dan pakai default.
    }
    return const PostFilter();
  }

  Future<void> setPostFilter(PostFilter filter) =>
      _prefs.setString(_filterKey, jsonEncode(filter.toJson()));
}
