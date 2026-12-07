import 'package:shared_preferences/shared_preferences.dart';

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
}
