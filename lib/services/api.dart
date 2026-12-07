import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/post.dart';

/// API publik Sankaku — tamu anonim, tanpa kunci API.
///
/// Host utama yang terverifikasi 2026-12-07:
/// GET https://sankakuapi.com/posts?lang=en&page=1&limit=20&tags=TAG
/// balas 200, JSON array post, Access-Control-Allow-Origin: *.
///
/// MASALAH yang terbukti di HP Fiz (2026-12-08 00:47, VPN sudah nyala):
/// APK gagal memuat dengan "SocketException: Failed host lookup:
/// 'sankakuapi.com' (errno = 7)" — DNS sistem HP tidak bisa
/// me-resolve sankakuapi.com (kemungkinan diblokir ISP), padahal di
/// browser Brave di HP yang sama host itu ke-load (Brave pakai DNS
/// sendiri). Karena itu ApiClient ini TIDAK langsung gagal di host
/// pertama, melainkan mencoba host berikutnya secara berurutan, lalu
/// proxy Cloudflare Worker (kalau diisi di Pengaturan) sebagai
/// fallback terakhir.
///
/// Host yang dicoba, berurutan:
/// 1. https://sankakuapi.com — utama, JSON terverifikasi.
/// 2. https://i.sankakuapi.com — host kedua yang terverifikasi
///    membalas 200 dengan JSON array post bentuk sama (cek
///    2026-12-08: balas `[]` dari IP egress VM ini — sama seperti
///    host utama yang kadang juga membalas `[]` dari IP tertentu;
///    jawaban kosong diperlakukan sebagai "coba host berikutnya").
/// 3. https://capi-v2.sankakucomplex.com — upstream resmi yang dipakai
///    aplikasi ori / gallery-dl (GET /posts dengan query yang sama).
///    BELUM terverifikasi dari VM ini (di sini balas 403 dari nginx,
///    kemungkinan Cloudflare memblokir IP datacenter). Dicoba saja:
///    kalau balas non-200, dilewati — tidak pernah dianggap sukses.
/// 4. Proxy Cloudflare Worker (kalau URL-nya diisi di Pengaturan) —
///    lihat proxy/worker.js. Worker itu sendiri mencoba host 1-3.
///
/// Login/favorit/vote TIDAK dipakai di v0.2.0 (ditunda oleh Fiz).
class SankakuApi {
  SankakuApi({http.Client? client, String Function()? proxyUrlProvider})
      : _client = client ?? http.Client(),
        _proxyUrlFn = proxyUrlProvider;

  final http.Client _client;
  final String Function()? _proxyUrlFn;

  static const String baseUrl = 'https://sankakuapi.com';
  static const int pageSize = 20;

  /// Host API yang dicoba berurutan (lihat komentar kelas).
  static const List<String> apiHosts = [
    'https://sankakuapi.com',
    'https://i.sankakuapi.com',
    'https://capi-v2.sankakucomplex.com',
  ];

  /// Batas waktu per host, bukan per pemanggilan. Rantai fallback
  /// (3 host + proxy) tidak boleh menggantung terlalu lama.
  static const Duration attemptTimeout = Duration(seconds: 12);

  /// Host yang berhasil menjawab pada pemanggilan terakhir
  /// (untuk diagnosis di UI). null kalau belum ada yang berhasil.
  String? lastUsedHost;

  /// Host yang dicoba pada pemanggilan terakhir (untuk pesan error).
  List<String> lastTriedHosts = const [];

  /// Header request. User-Agent browser sengaja dipakai: API ini
  /// pernah membalas `[]` kosong / gagal dari IP datacenter saat
  /// header-nya minim, dan membalas post normal dengan header
  /// browser lengkap (terverifikasi 2026-12-08 lewat curl).
  static const Map<String, String> _headers = {
    'Accept': 'application/json',
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36',
    'Referer': 'https://www.sankakucomplex.com/',
  };

  /// URL proxy yang sedang aktif (sudah dinormalisasi), '' kalau kosong.
  String get proxyUrl => normalizeProxyUrl(_proxyUrlFn?.call() ?? '');

  /// Normalisasi URL proxy: buang spasi + garis miring akhir.
  /// Dipakai juga saat menyimpan setelan, jadi nilai yang tersimpan
  /// dan yang dipakai selalu konsisten.
  static String normalizeProxyUrl(String raw) {
    var v = raw.trim();
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  /// URL media (preview/sample/file) — lewat proxy kalau proxy diisi.
  ///
  /// Alasan: gambar/video juga dari domain sankakucomplex.com yang
  /// DNS-nya bisa sama-sama ke-blok di HP Fiz. Kalau proxy diisi,
  /// SEMUA media dilewatkan Worker (`/media?u=<url>`) supaya konsisten
  /// dengan API; kalau proxy kosong, URL asli dipakai apa adanya.
  /// Unduhan file asli (launchUrl ke browser) tetap memakai URL asli,
  /// karena browser punya DNS sendiri.
  String mediaUrl(String url) {
    if (url.isEmpty) return url;
    final proxy = proxyUrl;
    if (proxy.isEmpty) return url;
    return '$proxy/media?u=${Uri.encodeComponent(url)}';
  }

  /// Bentuk URL request /posts untuk satu host.
  static Uri postsUri(
    String host, {
    String tags = '',
    int page = 1,
    int limit = pageSize,
  }) {
    return Uri.parse('$host/posts').replace(queryParameters: {
      'lang': 'en',
      'page': '$page',
      'limit': '$limit',
      if (tags.trim().isNotEmpty) 'tags': tags.trim(),
    });
  }

  /// Ambil satu halaman post. [tags] kosong = feed terbaru.
  /// [page] mulai dari 1.
  ///
  /// Mencoba host satu per satu; hanya gagal total kalau SEMUA host
  /// (termasuk proxy, kalau diisi) gagal atau mengembalikan jawaban
  /// kosong. Kalau semua host mengembalikan `[]`, dikembalikan `[]`
  /// (pencarian tag yang memang tidak ada hasilnya bukan error).
  Future<List<SankakuPost>> fetchPosts({
    String tags = '',
    int page = 1,
    int limit = pageSize,
  }) async {
    final tried = <String>[];
    final failures = <String>[];
    final candidates = <({String label, Uri uri})>[
      for (final host in apiHosts)
        (label: host, uri: postsUri(host, tags: tags, page: page, limit: limit)),
    ];
    final proxy = proxyUrl;
    if (proxy.isNotEmpty) {
      candidates.add((
        label: 'proxy $proxy',
        uri: postsUri(proxy, tags: tags, page: page, limit: limit),
      ));
    }

    for (final candidate in candidates) {
      final posts = await _tryHost(candidate.uri, candidate.label, tried, failures);
      if (posts != null) {
        lastTriedHosts = tried;
        return posts;
      }
    }

    lastTriedHosts = tried;
    final onlyEmpty = failures.isNotEmpty &&
        failures.every((f) => f.contains('jawaban kosong'));
    if (onlyEmpty) return const [];

    throw SankakuApiException(
      'Gagal memuat dari semua host yang dicoba.',
      isDnsFailure: failures.any((f) => f.contains('DNS')),
      triedHosts: List.unmodifiable(tried),
      detail: failures.join('; '),
    );
  }

  /// Satu percobaan ke satu host.
  ///
  /// Kembalikan daftar post kalau host ini berhasil, atau null kalau
  /// host ini harus dilewati (error jaringan / status tidak bisa
  /// dipakai / jawaban kosong). Alasan kegagalan dicatat di [failures]
  /// supaya bisa ditampilkan di UI, bukan ditelan diam-diam.
  Future<List<SankakuPost>?> _tryHost(
    Uri uri,
    String label,
    List<String> tried,
    List<String> failures,
  ) async {
    tried.add(label);
    try {
      final res = await _client
          .get(uri, headers: _headers)
          .timeout(attemptTimeout);
      if (res.statusCode != 200) {
        failures.add('$label: HTTP ${res.statusCode}');
        return null;
      }
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        // Server membalas objek error, mis. {"success":false,
        // "code":"snackbar_account_is_private"} untuk tag fav: akun
        // privat. Bukan daftar post — catat kodenya, coba host lain.
        final code = decoded['code'] ?? decoded['error'] ?? 'error';
        failures.add('$label: $code');
        return null;
      }
      if (decoded is! List) {
        failures.add('$label: respons bukan daftar post');
        return null;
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
      if (posts.isEmpty) {
        // Feed kosong dari host ini. API ini pernah mengembalikan []
        // kosong dari IP tertentu padahal feed seharusnya tidak kosong,
        // jadi coba host berikutnya dulu; kalau semua kosong, hasil
        // akhirnya tetap [] (lihat fetchPosts).
        failures.add('$label: jawaban kosong');
        return null;
      }
      lastUsedHost = label;
      return posts;
    } on TimeoutException {
      failures.add('$label: timeout');
      return null;
    } on SocketException catch (e) {
      failures.add('$label: DNS/jaringan (${_shortSocketMessage(e)})');
      return null;
    } on http.ClientException catch (e) {
      // package:http membungkus SocketException jadi ClientException
      // ("ClientException with SocketException: Failed host lookup..."),
      // jadi cek isi pesannya juga.
      final msg = e.message;
      if (_looksLikeDnsMessage(msg)) {
        failures.add('$label: DNS ($msg)');
      } else {
        failures.add('$label: $msg');
      }
      return null;
    } on FormatException {
      failures.add('$label: respons bukan JSON');
      return null;
    }
  }

  static String _shortSocketMessage(SocketException e) {
    final msg = e.message;
    // "Failed host lookup: 'sankakuapi.com'" — potong OS error yang
    // panjang, cukup inti pesannya.
    if (msg.contains('Failed host lookup')) return 'Failed host lookup';
    if (msg.isNotEmpty) return msg;
    return e.toString();
  }

  static bool _looksLikeDnsMessage(String message) {
    final s = message.toLowerCase();
    return s.contains('failed host lookup') ||
        s.contains('socketexception') ||
        s.contains('no address associated with hostname') ||
        s.contains('errno = 7');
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
  const SankakuApiException(
    this.message, {
    this.isDnsFailure = false,
    this.triedHosts = const [],
    this.detail = '',
  });

  /// Pesan singkat untuk UI.
  final String message;

  /// true kalau setidaknya satu host gagal karena DNS/jaringan
  /// (kasus HP Fiz: "Failed host lookup"). UI memakai ini untuk
  /// menampilkan saran yang tepat (VPN / URL Proxy), bukan sekadar
  /// "coba lagi".
  final bool isDnsFailure;

  /// Host yang sudah dicoba, berurutan (untuk ditampilkan di UI).
  final List<String> triedHosts;

  /// Rincian kegagalan per host ("host: alasan; host: alasan").
  final String detail;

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
