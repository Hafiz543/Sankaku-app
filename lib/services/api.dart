import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/post.dart';

/// API publik sankakuapi.com — terverifikasi 2026-12-07:
/// GET https://sankakuapi.com/posts?lang=en&page=1&limit=20&tags=TAG
/// balas 200, JSON array post, Access-Control-Allow-Origin: *.
/// TIDAK ada kunci API. Tamu anonim bisa baca post publik.
/// Login/favorit/vote TIDAK dipakai di v0.1.0 (ditunda oleh Fiz).
class SankakuApi {
  SankakuApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String baseUrl = 'https://sankakuapi.com';
  static const int pageSize = 20;

  /// Ambil satu halaman post. [tags] kosong = feed terbaru.
  /// [page] mulai dari 1.
  Future<List<SankakuPost>> fetchPosts({
    String tags = '',
    int page = 1,
    int limit = pageSize,
  }) async {
    final uri = Uri.parse('$baseUrl/posts').replace(queryParameters: {
      'lang': 'en',
      'page': '$page',
      'limit': '$limit',
      if (tags.trim().isNotEmpty) 'tags': tags.trim(),
    });
    final res = await _client
        .get(uri, headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw SankakuApiException(
        'Server menjawab ${res.statusCode} (coba lagi nanti).',
      );
    }
    final decoded = jsonDecode(res.body);
    if (decoded is! List) {
      throw const SankakuApiException('Respons API bukan daftar post.');
    }
    final posts = <SankakuPost>[];
    for (final item in decoded) {
      if (item is Map<String, dynamic>) {
        final post = SankakuPost.fromJson(item);
        // Kartu tanpa preview dilewati (sebagian video tamu anonim
        // tidak punya URL file/preview) — jangan tampilkan kartu kosong.
        if (post.id.isNotEmpty && post.previewUrl.isNotEmpty) {
          posts.add(post);
        }
      }
    }
    return posts;
  }

  /// Feed "Mengikuti": gabung post terbaru dari tiap tag yang diikuti,
  /// buang duplikat (by id), urutkan dari yang terbaru.
  /// Satu request per tag — sengaja, karena API publik tidak punya
  /// endpoint gabungan untuk tag yang diikuti.
  Future<List<SankakuPost>> fetchFollowing(List<String> tags) async {
    final seen = <String>{};
    final all = <SankakuPost>[];
    for (final tag in tags) {
      final posts = await fetchPosts(tags: tag, page: 1);
      for (final post in posts) {
        if (seen.add(post.id)) all.add(post);
      }
    }
    all.sort((a, b) =>
        (b.createdAtSeconds ?? 0).compareTo(a.createdAtSeconds ?? 0));
    return all;
  }

  void close() => _client.close();
}

class SankakuApiException implements Exception {
  const SankakuApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Tag populer untuk baris "Trending tags" di Browse.
///
/// API publik tidak menyediakan endpoint trending, jadi daftar ini
/// adalah kurasi tag dengan post_count besar (terverifikasi lewat
/// field count di respons post). Mengetuk tag = mencari tag itu.
/// Daftar ini data statis, bukan klaim dari API.
const List<String> kTrendingTags = [
  'blue_archive',
  'genshin_impact',
  'original',
  'hololive',
  'azur_lane',
  'fate_grand_order',
  'arknights',
  'touhou',
  'vocaloid',
  'umamusume',
];
