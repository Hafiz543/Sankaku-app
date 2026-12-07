import 'dart:convert';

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
}
