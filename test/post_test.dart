import 'package:flutter_test/flutter_test.dart';
import 'package:sankaku_app/models/post.dart';

/// Contoh JSON meniru respons API yang terverifikasi
/// (GET sankakuapi.com/posts?lang=en&page=1&limit=2).
Map<String, dynamic> samplePostJson({
  String fileExt = 'jpg',
  String fileType = 'image/jpeg',
  String rating = 'e',
  int? duration,
}) {
  return {
    'id': 'PVaDxvo4Lab',
    'rating': rating,
    'author': {'name': 'Ragnarok', 'display_name': 'Ragnarok'},
    'sample_url': 'https://example.com/sample.webp',
    'preview_url': 'https://example.com/preview.avif',
    'file_url': 'https://example.com/file.$fileExt',
    'width': 2220,
    'height': 3106,
    'file_size': 3085975,
    'file_ext': fileExt,
    'file_type': fileType,
    'fav_count': 1,
    'total_score': 5,
    'created_at': {'s': 1796655898, 'n': 0},
    'duration': duration,
    'tags': [
      {
        'id': 'pPVaDKLMbG5',
        'name_en': 'Original',
        'type': 3,
        'post_count': 7903797,
        'tagName': 'original',
      },
      {
        'id': 'xkrXvGlOMeK',
        'name_en': null,
        'type': 1,
        'post_count': 1054,
        'tagName': 'onedoo',
      },
    ],
  };
}

void main() {
  test('parse post gambar dari JSON API', () {
    final post = SankakuPost.fromJson(samplePostJson());
    expect(post.id, 'PVaDxvo4Lab');
    expect(post.rating, 'e');
    expect(post.authorName, 'Ragnarok');
    expect(post.width, 2220);
    expect(post.height, 3106);
    expect(post.favCount, 1);
    expect(post.totalScore, 5);
    expect(post.isVideo, isFalse);
    expect(post.isGif, isFalse);
    expect(post.tags.length, 2);
    expect(post.tags.first.label, 'Original');
    expect(post.tags.first.groupLabel, 'Seri');
    expect(post.tags.last.groupLabel, 'Seniman');
    expect(post.aspectRatio, closeTo(2220 / 3106, 0.001));
    expect(post.ratingLabel, 'Explicit');
  });

  test('video terdeteksi dari file_type mp4, durasi tidak dikarang', () {
    final post = SankakuPost.fromJson(samplePostJson(
      fileExt: 'mp4',
      fileType: 'video/mp4',
    ));
    expect(post.isVideo, isTrue);
    // API tidak selalu mengirim durasi: kalau tidak ada, tetap null.
    expect(post.durationSeconds, isNull);
    expect(formatDuration(post.durationSeconds), isNull);
  });

  test('durasi video dipakai kalau API mengirimnya', () {
    final post = SankakuPost.fromJson(samplePostJson(
      fileExt: 'mp4',
      fileType: 'video/mp4',
      duration: 125,
    ));
    expect(post.durationSeconds, 125);
    expect(formatDuration(post.durationSeconds), '2:05');
  });

  test('formatDuration', () {
    expect(formatDuration(null), isNull);
    expect(formatDuration(0), isNull);
    expect(formatDuration(42), '0:42');
    expect(formatDuration(600), '10:00');
  });

  test('GIF terdeteksi dari file_ext', () {
    final post = SankakuPost.fromJson(samplePostJson(
      fileExt: 'gif',
      fileType: 'image/gif',
    ));
    expect(post.isGif, isTrue);
    expect(post.isVideo, isFalse);
  });

  test('filter rating', () {
    final safe = SankakuPost.fromJson(samplePostJson(rating: 's'));
    final explicit = SankakuPost.fromJson(samplePostJson(rating: 'e'));
    expect(postMatchesRating(safe, 'semua'), isTrue);
    expect(postMatchesRating(explicit, 'semua'), isTrue);
    expect(postMatchesRating(safe, 's'), isTrue);
    expect(postMatchesRating(explicit, 's'), isFalse);
    expect(postMatchesRating(safe, 'aman'), isTrue);
    expect(postMatchesRating(explicit, 'e'), isTrue);
    expect(postMatchesRating(safe, 'q'), isFalse);
  });
}
