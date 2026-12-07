import 'package:flutter_test/flutter_test.dart';
import 'package:sankaku_app/models/post.dart';
import 'package:sankaku_app/services/post_filter.dart';

SankakuPost post(
  String id, {
  String rating = 's',
  int score = 0,
  int fav = 0,
  int created = 100000,
  int width = 800,
  int height = 600,
  String fileExt = 'jpg',
  String fileType = 'image/jpeg',
  String author = 'Alice',
  bool inBook = false,
  bool hasChildren = false,
}) {
  return SankakuPost(
    id: id,
    rating: rating,
    previewUrl: 'https://example.com/p-$id',
    sampleUrl: 'https://example.com/s-$id',
    fileUrl: 'https://example.com/f-$id',
    width: width,
    height: height,
    fileExt: fileExt,
    fileType: fileType,
    favCount: fav,
    totalScore: score,
    tags: const [],
    authorName: author,
    createdAtSeconds: created,
    inVisiblePool: inBook,
    hasChildren: hasChildren,
  );
}

void main() {
  group('applyPostFilter', () {
    test('default: hanya urut tanggal terbaru dulu', () {
      final list = applyPostFilter(
        [post('a', created: 10), post('b', created: 30), post('c', created: 20)],
        const PostFilter(),
      );
      expect(list.map((p) => p.id).toList(), ['b', 'c', 'a']);
    });

    test('rating: hanya yang cocok', () {
      final list = applyPostFilter(
        [post('a', rating: 's'), post('b', rating: 'e'), post('c', rating: 'q')],
        const PostFilter(),
        ratingFilter: 'e',
      );
      expect(list.map((p) => p.id).toList(), ['b']);
    });

    test('orderBy score: skor tertinggi dulu', () {
      final list = applyPostFilter(
        [post('a', score: 5), post('b', score: 50), post('c', score: 10)],
        const PostFilter(orderBy: 'score'),
      );
      expect(list.map((p) => p.id).toList(), ['b', 'c', 'a']);
    });

    test('orderBy acak: isi sama, urutan boleh beda', () {
      final src = [post('a'), post('b'), post('c'), post('d')];
      final list = applyPostFilter(src, const PostFilter(orderBy: 'acak'));
      expect(list.map((p) => p.id).toSet(), {'a', 'b', 'c', 'd'});
      expect(list, hasLength(4));
    });

    test('dateRange: hanya dalam rentang (now disuntik)', () {
      // now = 1.000.000 detik; minggu ini = >= 1.000.000 - 604800.
      final list = applyPostFilter(
        [
          post('baru', created: 900000),
          post('lama', created: 100000),
        ],
        const PostFilter(dateRange: 'week'),
        nowSeconds: 1000000,
      );
      expect(list.map((p) => p.id).toList(), ['baru']);
    });

    test('threshold: skor di bawah batas dibuang', () {
      final list = applyPostFilter(
        [post('a', score: 3), post('b', score: 10), post('c', score: 7)],
        const PostFilter(threshold: 7),
      );
      expect(list.map((p) => p.id).toList(), ['b', 'c']);
    });

    test('hideInBooks: pool dan turunan dibuang', () {
      final list = applyPostFilter(
        [
          post('a'),
          post('b', inBook: true),
          post('c', hasChildren: true),
        ],
        const PostFilter(hideInBooks: true),
      );
      expect(list.map((p) => p.id).toList(), ['a']);
    });

    test('size: kecil/sedang/besar pakai sisi terpanjang', () {
      final src = [
        post('kecil', width: 800, height: 600),
        post('sedang', width: 1500, height: 1000),
        post('besar', width: 3000, height: 2000),
      ];
      expect(
        applyPostFilter(src, const PostFilter(size: 'small'))
            .map((p) => p.id)
            .toList(),
        ['kecil'],
      );
      expect(
        applyPostFilter(src, const PostFilter(size: 'medium'))
            .map((p) => p.id)
            .toList(),
        ['sedang'],
      );
      expect(
        applyPostFilter(src, const PostFilter(size: 'large'))
            .map((p) => p.id)
            .toList(),
        ['besar'],
      );
    });

    test('fileType: gambar/video/gif', () {
      final src = [
        post('img'),
        post('vid', fileExt: 'mp4', fileType: 'video/mp4'),
        post('gif', fileExt: 'gif', fileType: 'image/gif'),
      ];
      expect(
        applyPostFilter(src, const PostFilter(fileType: 'video'))
            .map((p) => p.id)
            .toList(),
        ['vid'],
      );
      expect(
        applyPostFilter(src, const PostFilter(fileType: 'gif'))
            .map((p) => p.id)
            .toList(),
        ['gif'],
      );
      expect(
        applyPostFilter(src, const PostFilter(fileType: 'image'))
            .map((p) => p.id)
            .toList(),
        ['img'],
      );
    });

    test('uploader: cocok sebagian nama, tidak peka huruf', () {
      final list = applyPostFilter(
        [post('a', author: 'Ragnarok'), post('b', author: 'Alice')],
        const PostFilter(uploader: 'ragna'),
      );
      expect(list.map((p) => p.id).toList(), ['a']);
    });
  });

  group('PostFilter', () {
    test('extraApiTags: fav:username, kosong kalau tidak diisi', () {
      expect(const PostFilter(favoritedBy: 'Ragnarok').extraApiTags,
          'fav:Ragnarok');
      expect(const PostFilter().extraApiTags, '');
    });

    test('isDefault: default true, berubah apa pun false', () {
      expect(const PostFilter().isDefault, isTrue);
      expect(const PostFilter(hideInBooks: true).isDefault, isFalse);
      expect(const PostFilter(threshold: 5).isDefault, isFalse);
      expect(const PostFilter(uploader: 'x').isDefault, isFalse);
    });

    test('fromJson: nilai tidak dikenal kembali ke default', () {
      final f = PostFilter.fromJson({
        'orderBy': 'ngawur',
        'dateRange': 'all',
        'threshold': 'bukan-angka',
        'size': 'raksasa',
        'fileType': 'video',
        'favoritedBy': '  Ragnarok  ',
      });
      expect(f.orderBy, 'date');
      expect(f.threshold, isNull);
      expect(f.size, 'any');
      expect(f.fileType, 'video');
      expect(f.favoritedBy, 'Ragnarok');
    });

    test('toJson/fromJson bolak-balik sama', () {
      const f = PostFilter(
        orderBy: 'score',
        dateRange: 'month',
        threshold: 10,
        hideInBooks: true,
        size: 'large',
        fileType: 'video',
        favoritedBy: 'Ragnarok',
        uploader: 'Alice',
      );
      final back = PostFilter.fromJson(f.toJson());
      expect(back.toJson(), f.toJson());
    });

    test('dateRangeCutoffSeconds', () {
      expect(dateRangeCutoffSeconds('all', 1000000), isNull);
      expect(dateRangeCutoffSeconds('today', 1000000),
          1000000 - 86400);
      expect(dateRangeCutoffSeconds('week', 1000000),
          1000000 - 7 * 86400);
    });
  });
}
