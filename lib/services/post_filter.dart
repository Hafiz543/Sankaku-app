import 'dart:math';

import '../models/post.dart';

/// Panel Filter APK ori (screenshot Fiz, 2026-12-08):
/// Order By, Date, Rating, Threshold, Hide posts in books, Size,
/// File Type, Favorited by, Recommended, Uploader, Voted by.
///
/// Aturan jujur (jangan diklaim lebih dari ini):
/// - Order By / Date / Threshold / Hide in books / Size / File Type /
///   Uploader disaring CLIENT-SIDE dari post yang sudah dimuat
///   (API publik tidak menyediakan parameter untuk itu).
/// - Rating dan File Type juga client-side (sama seperti v0.1.0).
/// - Favorited by dikirim SERVER-SIDE sebagai tag `fav:<username>`
///   (sintaks ini terverifikasi: server membalas error
///   `snackbar_account_is_private` untuk akun privat, bukan
///   "tag tidak dikenal" — jadi operatornya dikenali server).
///   Akun privat / tidak ada → server membalas error object dan
///   feed gagal dimuat dengan pesan itu.
/// - Recommended dan Voted by BUTUH LOGIN / data server — TIDAK
///   diimplementasikan di sini (tidak ada fieldnya di PostFilter).
///   UI menampilkannya nonaktif dengan label "butuh login".

/// Urutan: 'date' (terbaru dulu), 'score' (skor tertinggi),
/// 'acak' (diacak sekali saat filter diterapkan).
const List<String> kOrderByValues = ['date', 'score', 'acak'];

String orderByLabel(String value) {
  switch (value) {
    case 'score':
      return 'Skor tertinggi';
    case 'acak':
      return 'Acak';
    default:
      return 'Date';
  }
}

/// Rentang tanggal: 'all', 'today', 'week', 'month', 'year'.
const List<String> kDateRangeValues = ['all', 'today', 'week', 'month', 'year'];

String dateRangeLabel(String value) {
  switch (value) {
    case 'today':
      return 'Hari ini';
    case 'week':
      return 'Minggu ini';
    case 'month':
      return 'Bulan ini';
    case 'year':
      return 'Tahun ini';
    default:
      return 'All time';
  }
}

/// Batas bawah created_at (detik Unix) untuk tiap rentang.
/// [nowSeconds] disuntikkan supaya bisa dites deterministik.
int? dateRangeCutoffSeconds(String range, int nowSeconds) {
  const day = 86400;
  switch (range) {
    case 'today':
      return nowSeconds - day;
    case 'week':
      return nowSeconds - 7 * day;
    case 'month':
      return nowSeconds - 30 * day;
    case 'year':
      return nowSeconds - 365 * day;
    default:
      return null;
  }
}

/// Ukuran post: 'any', 'small', 'medium', 'large'.
/// Batasnya (sisi terpanjang, piksel) — didefinisikan di sini supaya
/// jelas dan bisa dites:
/// - Kecil: sisi terpanjang < 1000
/// - Sedang: 1000–2000
/// - Besar: > 2000
/// Post tanpa ukuran (0×0) masuk "Kecil" supaya tidak hilang diam-diam.
const List<String> kSizeValues = ['any', 'small', 'medium', 'large'];

String sizeLabel(String value) {
  switch (value) {
    case 'small':
      return 'Kecil (< 1000px)';
    case 'medium':
      return 'Sedang (1000–2000px)';
    case 'large':
      return 'Besar (> 2000px)';
    default:
      return 'Any';
  }
}

bool postMatchesSize(SankakuPost post, String size) {
  if (size == 'any') return true;
  final longest = max(post.width, post.height);
  switch (size) {
    case 'small':
      return longest < 1000;
    case 'medium':
      return longest >= 1000 && longest <= 2000;
    case 'large':
      return longest > 2000;
    default:
      return true;
  }
}

/// Tipe file: 'any', 'image', 'video', 'gif'.
const List<String> kFileTypeValues = ['any', 'image', 'video', 'gif'];

String fileTypeLabel(String value) {
  switch (value) {
    case 'image':
      return 'Gambar';
    case 'video':
      return 'Video';
    case 'gif':
      return 'GIF';
    default:
      return 'Any';
  }
}

bool postMatchesFileType(SankakuPost post, String fileType) {
  switch (fileType) {
    case 'image':
      return !post.isVideo && !post.isGif;
    case 'video':
      return post.isVideo;
    case 'gif':
      return post.isGif;
    default:
      return true;
  }
}

/// "Hide posts in books": sembunyikan post yang masuk pool/buku
/// (in_visible_pool) atau punya turunan (has_children).
bool postIsInBook(SankakuPost post) => post.inVisiblePool || post.hasChildren;

/// Isi panel Filter, bisa disimpan (JSON) di SharedPreferences.
class PostFilter {
  const PostFilter({
    this.orderBy = 'date',
    this.dateRange = 'all',
    this.threshold,
    this.hideInBooks = false,
    this.size = 'any',
    this.fileType = 'any',
    this.favoritedBy = '',
    this.uploader = '',
  });

  factory PostFilter.fromJson(Map<String, dynamic> json) {
    String str(Object? v) => v is String ? v : '';
    int? threshold;
    final t = json['threshold'];
    if (t is int) {
      threshold = t;
    } else if (t is String) {
      threshold = int.tryParse(t);
    }
    return PostFilter(
      orderBy: kOrderByValues.contains(json['orderBy'])
          ? json['orderBy'] as String
          : 'date',
      dateRange: kDateRangeValues.contains(json['dateRange'])
          ? json['dateRange'] as String
          : 'all',
      threshold: threshold,
      hideInBooks: json['hideInBooks'] == true,
      size:
          kSizeValues.contains(json['size']) ? json['size'] as String : 'any',
      fileType: kFileTypeValues.contains(json['fileType'])
          ? json['fileType'] as String
          : 'any',
      favoritedBy: str(json['favoritedBy']).trim(),
      uploader: str(json['uploader']).trim(),
    );
  }

  /// Urutan: 'date' | 'score' | 'acak'.
  final String orderBy;

  /// Rentang tanggal: 'all' | 'today' | 'week' | 'month' | 'year'.
  final String dateRange;

  /// Skor minimum (total_score). null = tanpa batas.
  final int? threshold;

  /// true = sembunyikan post yang masuk pool/buku.
  final bool hideInBooks;

  /// Ukuran: 'any' | 'small' | 'medium' | 'large'.
  final String size;

  /// Tipe file: 'any' | 'image' | 'video' | 'gif'.
  final String fileType;

  /// Username yang post-nya difavoritkan — dikirim ke server
  /// sebagai tag `fav:<username>`. Kosong = tidak dipakai.
  final String favoritedBy;

  /// Username pengunggah — disaring client-side dari author.
  /// Kosong = tidak dipakai.
  final String uploader;

  /// Tag tambahan untuk query API (server-side): hanya `fav:`.
  /// Uploader TIDAK dikirim ke server (client-side, lihat di bawah).
  String get extraApiTags {
    if (favoritedBy.isEmpty) return '';
    return 'fav:$favoritedBy';
  }

  /// Apakah filter ini mengubah hasil dibanding default?
  /// (Dipakai untuk menampilkan penanda "Filter aktif".)
  bool get isDefault =>
      orderBy == 'date' &&
      dateRange == 'all' &&
      threshold == null &&
      !hideInBooks &&
      size == 'any' &&
      fileType == 'any' &&
      favoritedBy.isEmpty &&
      uploader.isEmpty;

  Map<String, dynamic> toJson() => {
        'orderBy': orderBy,
        'dateRange': dateRange,
        'threshold': threshold,
        'hideInBooks': hideInBooks,
        'size': size,
        'fileType': fileType,
        'favoritedBy': favoritedBy,
        'uploader': uploader,
      };

  PostFilter copyWith({
    String? orderBy,
    String? dateRange,
    int? threshold,
    bool clearThreshold = false,
    bool? hideInBooks,
    String? size,
    String? fileType,
    String? favoritedBy,
    String? uploader,
  }) {
    return PostFilter(
      orderBy: orderBy ?? this.orderBy,
      dateRange: dateRange ?? this.dateRange,
      threshold: clearThreshold ? null : (threshold ?? this.threshold),
      hideInBooks: hideInBooks ?? this.hideInBooks,
      size: size ?? this.size,
      fileType: fileType ?? this.fileType,
      favoritedBy: favoritedBy ?? this.favoritedBy,
      uploader: uploader ?? this.uploader,
    );
  }
}

/// Terapkan filter ke daftar post yang sudah dimuat.
///
/// [ratingFilter] ("semua"/"s"/"q"/"e") ikut diterapkan di sini
/// supaya satu tempat saja yang menyaring.
/// [nowSeconds] disuntikkan untuk tes deterministik (default: waktu
/// sekarang). [random] dipakai untuk urutan 'acak' — pengacakan
/// dilakukan SEKALI per pemanggilan apply (panggil apply hanya saat
/// filter/feed berubah, bukan di setiap build).
List<SankakuPost> applyPostFilter(
  List<SankakuPost> posts,
  PostFilter filter, {
  String ratingFilter = 'semua',
  int? nowSeconds,
  Random? random,
}) {
  final now = nowSeconds ??
      DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final cutoff = dateRangeCutoffSeconds(filter.dateRange, now);
  final uploaderNeedle = filter.uploader.trim().toLowerCase();

  var list = posts.where((p) {
    if (!postMatchesRating(p, ratingFilter)) return false;
    if (cutoff != null) {
      final created = p.createdAtSeconds;
      if (created == null || created < cutoff) return false;
    }
    if (filter.threshold != null && p.totalScore < filter.threshold!) {
      return false;
    }
    if (filter.hideInBooks && postIsInBook(p)) return false;
    if (!postMatchesSize(p, filter.size)) return false;
    if (!postMatchesFileType(p, filter.fileType)) return false;
    if (uploaderNeedle.isNotEmpty) {
      if (!p.authorName.toLowerCase().contains(uploaderNeedle)) {
        return false;
      }
    }
    return true;
  }).toList();

  switch (filter.orderBy) {
    case 'score':
      list.sort((a, b) => b.totalScore.compareTo(a.totalScore));
      break;
    case 'acak':
      list.shuffle(random);
      break;
    default:
      // 'date': terbaru dulu (created_at). Post tanpa tanggal
      // dianggap paling lama supaya tidak mengacaukan urutan.
      list.sort((a, b) =>
          (b.createdAtSeconds ?? 0).compareTo(a.createdAtSeconds ?? 0));
      break;
  }
  return list;
}
