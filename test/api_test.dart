import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sankaku_app/services/api.dart';

Map<String, dynamic> postJson(String id, {int created = 100}) {
  return {
    'id': id,
    'rating': 's',
    'author': {'name': 'A', 'display_name': 'A'},
    'sample_url': 'https://example.com/s-$id.webp',
    'preview_url': 'https://example.com/p-$id.avif',
    'file_url': 'https://example.com/f-$id.jpg',
    'width': 800,
    'height': 600,
    'file_ext': 'jpg',
    'file_type': 'image/jpeg',
    'fav_count': 3,
    'total_score': 7,
    'created_at': {'s': created, 'n': 0},
    'tags': [],
  };
}

void main() {
  test('fetchPosts parse array + lewati post tanpa preview', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/posts');
      expect(request.url.queryParameters['tags'], 'blue_archive');
      expect(request.url.queryParameters['page'], '1');
      final body = jsonEncode([
        postJson('a'),
        {...postJson('b'), 'preview_url': ''}, // tanpa preview -> dilewati
        postJson('c'),
      ]);
      return http.Response(body, 200);
    });
    final api = SankakuApi(client: client);
    final posts = await api.fetchPosts(tags: 'blue_archive');
    expect(posts.map((p) => p.id).toList(), ['a', 'c']);
    api.close();
  });

  test('fetchPosts lempar pesan jelas saat server error', () async {
    final client = MockClient((_) async => http.Response('nope', 500));
    final api = SankakuApi(client: client);
    await expectLater(
      api.fetchPosts(),
      throwsA(isA<SankakuApiException>()),
    );
    api.close();
  });

  test('fetchFollowing gabung + dedupe + urut terbaru', () async {
    final client = MockClient((request) async {
      final tag = request.url.queryParameters['tags'];
      if (tag == 'tag_a') {
        return http.Response(
            jsonEncode([postJson('x', created: 10), postJson('y', created: 30)]),
            200);
      }
      return http.Response(
          jsonEncode([postJson('y', created: 30), postJson('z', created: 20)]),
          200);
    });
    final api = SankakuApi(client: client);
    final posts = await api.fetchFollowing(['tag_a', 'tag_b']);
    expect(posts.map((p) => p.id).toList(), ['y', 'z', 'x']);
    api.close();
  });

  test('fallback: host pertama DNS gagal, host kedua berhasil', () async {
    final client = MockClient((request) async {
      if (request.url.host == 'sankakuapi.com') {
        throw const SocketException("Failed host lookup: 'sankakuapi.com'");
      }
      return http.Response(jsonEncode([postJson('a')]), 200);
    });
    final api = SankakuApi(client: client);
    final posts = await api.fetchPosts();
    expect(posts.map((p) => p.id).toList(), ['a']);
    expect(api.lastUsedHost, 'https://i.sankakuapi.com');
    expect(api.lastTriedHosts.first, 'https://sankakuapi.com');
    api.close();
  });

  test('fallback: ClientException berisi SocketException dihitung DNS', () async {
    final client = MockClient((_) async {
      throw http.ClientException(
        "ClientException with SocketException: Failed host lookup: "
        "'sankakuapi.com' (OS Error: No address associated with "
        "hostname, errno = 7)",
      );
    });
    final api = SankakuApi(client: client);
    try {
      await api.fetchPosts();
      fail('harusnya lempar SankakuApiException');
    } on SankakuApiException catch (e) {
      expect(e.isDnsFailure, isTrue);
      expect(e.triedHosts, hasLength(3));
      expect(e.detail, contains('DNS'));
    }
    api.close();
  });

  test('fallback: semua host jawab kosong -> [] (bukan error)', () async {
    final client = MockClient((_) async => http.Response('[]', 200));
    final api = SankakuApi(client: client);
    expect(await api.fetchPosts(), isEmpty);
    expect(api.lastTriedHosts, hasLength(3));
    api.close();
  });

  test('fallback: respons objek error (fav: akun privat) dicoba ke host lain', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response(
        jsonEncode({
          'success': false,
          'code': 'snackbar_account_is_private',
          'error': 'snackbar_account_is_private',
        }),
        200,
      );
    });
    final api = SankakuApi(client: client);
    try {
      await api.fetchPosts(tags: 'fav:Ragnarok');
      fail('harusnya lempar SankakuApiException');
    } on SankakuApiException catch (e) {
      expect(calls, 3); // 3 host dicoba, proxy kosong tidak dicoba
      expect(e.detail, contains('snackbar_account_is_private'));
    }
    api.close();
  });

  test('fallback: proxy dipakai kalau semua host langsung gagal', () async {
    const proxy = 'https://sankaku-proxy.test.workers.dev';
    final client = MockClient((request) async {
      if (request.url.host == 'sankaku-proxy.test.workers.dev') {
        return http.Response(jsonEncode([postJson('p')]), 200);
      }
      throw const SocketException("Failed host lookup: 'x'");
    });
    final api = SankakuApi(
      client: client,
      proxyUrlProvider: () => '$proxy/', // garis miring akhir dibuang
    );
    expect(api.proxyUrl, proxy);
    final posts = await api.fetchPosts();
    expect(posts.map((p) => p.id).toList(), ['p']);
    expect(api.lastUsedHost, 'proxy $proxy');
    api.close();
  });

  test('normalizeProxyUrl buang spasi + garis miring akhir', () {
    expect(SankakuApi.normalizeProxyUrl('  https://x.dev/// '),
        'https://x.dev');
    expect(SankakuApi.normalizeProxyUrl(''), '');
  });

  test('mediaUrl lewat proxy kalau diisi, asli kalau kosong', () {
    final withProxy = SankakuApi(proxyUrlProvider: () => 'https://p.dev');
    expect(
      withProxy.mediaUrl('https://v.sankakucomplex.com/data/preview/a.avif'),
      'https://p.dev/media?u=https%3A%2F%2Fv.sankakucomplex.com%2Fdata%2Fpreview%2Fa.avif',
    );
    expect(withProxy.mediaUrl(''), '');
    final direct = SankakuApi();
    expect(
      direct.mediaUrl('https://v.sankakucomplex.com/data/preview/a.avif'),
      'https://v.sankakucomplex.com/data/preview/a.avif',
    );
    withProxy.close();
    direct.close();
  });
}
