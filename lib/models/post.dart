/// Model post dari API publik sankakuapi.com.
///
/// Bentuk JSON yang terverifikasi (GET /posts?lang=en&page=1&limit=20):
/// id, rating ("s"/"q"/"e"), preview_url, sample_url, file_url,
/// width/height, file_ext, file_type, fav_count, total_score,
/// tags[] (name_en / tagName, type), created_at {s: unix}.
/// Durasi video TIDAK selalu ada di respons — kalau tidak ada, durasi
/// dianggap tidak diketahui dan badge hanya menampilkan "VIDEO".
/// Jangan pernah mengarang durasi.
class SankakuTag {
  const SankakuTag({
    required this.name,
    required this.type,
    this.nameEn,
    this.count = 0,
  });

  factory SankakuTag.fromJson(Map<String, dynamic> json) {
    final rawName = json['tagName'] ?? json['name'] ?? '';
    final nameEn = json['name_en'];
    return SankakuTag(
      name: rawName is String ? rawName : rawName.toString(),
      nameEn: nameEn is String ? nameEn : null,
      type: json['type'] is int ? json['type'] as int : 0,
      count: json['post_count'] is int
          ? json['post_count'] as int
          : (json['count'] is int ? json['count'] as int : 0),
    );
  }

  /// Nama tag untuk pencarian (snake_case, mis. "blue_archive").
  final String name;

  /// Nama Inggris untuk ditampilkan, kalau ada.
  final String? nameEn;

  /// 0 = umum, 1 = seniman, 3 = seri, 4 = karakter, 5 = meta.
  final int type;
  final int count;

  /// Label tampilan: nama Inggris kalau ada, kalau tidak nama tag.
  String get label {
    final en = nameEn;
    if (en != null && en.trim().isNotEmpty) return en;
    return name.replaceAll('_', ' ');
  }

  /// Kelompok tag untuk viewer, meniru pengelompokan web v1.
  String get groupLabel {
    switch (type) {
      case 1:
        return 'Seniman';
      case 3:
        return 'Seri';
      case 4:
        return 'Karakter';
      case 5:
        return 'Meta';
      default:
        return 'Umum';
    }
  }
}

class SankakuPost {
  const SankakuPost({
    required this.id,
    required this.rating,
    required this.previewUrl,
    required this.sampleUrl,
    required this.fileUrl,
    required this.width,
    required this.height,
    required this.fileExt,
    required this.fileType,
    required this.favCount,
    required this.totalScore,
    required this.tags,
    required this.authorName,
    this.durationSeconds,
    this.createdAtSeconds,
    this.inVisiblePool = false,
    this.hasChildren = false,
  });

  factory SankakuPost.fromJson(Map<String, dynamic> json) {
    String str(Object? v) => v is String ? v : (v?.toString() ?? '');
    int integer(Object? v) => v is int ? v : (int.tryParse('$v') ?? 0);

    final tagsJson = json['tags'];
    final tags = <SankakuTag>[];
    if (tagsJson is List) {
      for (final t in tagsJson) {
        if (t is Map<String, dynamic>) tags.add(SankakuTag.fromJson(t));
      }
    }

    final author = json['author'];
    final authorName =
        author is Map<String, dynamic> ? str(author['display_name'] ?? author['name']) : '';

    // Durasi video: API tidak selalu mengirimnya. Cek beberapa kunci
    // yang mungkin, dan terima hanya angka > 0. Kalau tidak ada,
    // durationSeconds tetap null (badge durasi tidak ditampilkan).
    int? duration;
    for (final key in ['duration', 'video_duration', 'file_duration']) {
      final v = json[key];
      if (v is num && v > 0) {
        duration = v.round();
        break;
      }
      if (v is String) {
        final parsed = double.tryParse(v);
        if (parsed != null && parsed > 0) {
          duration = parsed.round();
          break;
        }
      }
    }

    int? createdAt;
    final created = json['created_at'];
    if (created is Map<String, dynamic>) {
      final s = created['s'];
      if (s is int) createdAt = s;
    } else if (created is int) {
      createdAt = created;
    }

    return SankakuPost(
      id: str(json['id']),
      rating: str(json['rating']).toLowerCase(),
      previewUrl: str(json['preview_url']),
      sampleUrl: str(json['sample_url']).isNotEmpty
          ? str(json['sample_url'])
          : str(json['preview_url']),
      fileUrl: str(json['file_url']),
      width: integer(json['width']),
      height: integer(json['height']),
      fileExt: str(json['file_ext']).toLowerCase(),
      fileType: str(json['file_type']).toLowerCase(),
      favCount: integer(json['fav_count']),
      totalScore: integer(json['total_score']),
      tags: tags,
      authorName: authorName,
      durationSeconds: duration,
      createdAtSeconds: createdAt,
      // "Hide posts in books" (Filter): post yang masuk pool/buku
      // (in_visible_pool) atau punya turunan (has_children).
      inVisiblePool: json['in_visible_pool'] == true,
      hasChildren: json['has_children'] == true,
    );
  }

  final String id;
  final String rating;
  final String previewUrl;
  final String sampleUrl;
  final String fileUrl;
  final int width;
  final int height;
  final String fileExt;
  final String fileType;
  final int favCount;
  final int totalScore;
  final List<SankakuTag> tags;
  final String authorName;
  final int? durationSeconds;
  final int? createdAtSeconds;

  /// true kalau post ini masuk pool/buku yang terlihat
  /// (field JSON `in_visible_pool`).
  final bool inVisiblePool;

  /// true kalau post ini punya post turunan
  /// (field JSON `has_children`).
  final bool hasChildren;

  bool get isVideo =>
      fileType.startsWith('video/') ||
      const {'mp4', 'webm', 'mov', 'm4v'}.contains(fileExt);

  bool get isGif => fileExt == 'gif' || fileType.contains('gif');

  /// Rasio aspek untuk grid (fallback 1:1 kalau ukuran tidak ada).
  double get aspectRatio {
    if (width > 0 && height > 0) return width / height;
    return 1;
  }

  /// Label rating untuk filter.
  String get ratingLabel {
    switch (rating) {
      case 's':
        return 'Aman';
      case 'q':
        return 'Questionable';
      case 'e':
        return 'Explicit';
      default:
        return 'Lainnya';
    }
  }
}

/// Format durasi detik jadi "m:ss", mis. 42 -> "0:42", 125 -> "2:05".
/// Return null kalau durasi tidak diketahui.
String? formatDuration(int? seconds) {
  if (seconds == null || seconds <= 0) return null;
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// Filter rating: "semua", "s", "q", atau "e".
/// "aman" adalah alias untuk "s" (dipakai label UI).
bool postMatchesRating(SankakuPost post, String ratingFilter) {
  final f = ratingFilter.toLowerCase();
  if (f == 'semua' || f == 'all') return true;
  if (f == 'aman') return post.rating == 's';
  return post.rating == f;
}
