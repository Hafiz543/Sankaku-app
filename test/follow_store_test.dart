import 'package:flutter_test/flutter_test.dart';
import 'package:sankaku_app/services/follow_store.dart';
import 'package:sankaku_app/services/settings_store.dart';

void main() {
  test('follow/unfollow + normalisasi tag', () async {
    final store = InMemoryFollowStore();
    expect(await store.load(), isEmpty);

    await store.follow('Blue Archive');
    await store.follow('blue_archive'); // duplikat, jangan dobel
    await store.follow('  Genshin_Impact ');
    expect(await store.load(), ['blue_archive', 'genshin_impact']);
    expect(await store.isFollowing('BLUE_ARCHIVE'), isTrue);

    await store.unfollow('blue_archive');
    expect(await store.load(), ['genshin_impact']);
    expect(await store.isFollowing('blue_archive'), isFalse);
  });

  test('normalizeTag', () {
    expect(normalizeTag('Blue Archive'), 'blue_archive');
    expect(normalizeTag('  Hatsune_Miku  '), 'hatsune_miku');
    expect(normalizeTag(''), '');
  });

  test('AccountFollowStore belum dipakai sebelum login', () async {
    final store = AccountFollowStore();
    await expectLater(store.load(), throwsUnimplementedError);
    await expectLater(store.follow('x'), throwsUnimplementedError);
  });

  test('kolom grid dijepit 2-6', () {
    expect(clampGridColumns(2), 2);
    expect(clampGridColumns(6), 6);
    expect(clampGridColumns(1), 2);
    expect(clampGridColumns(99), 6);
    expect(clampGridColumns(4), 4);
  });

  test('label filter rating', () {
    expect(ratingFilterLabel('semua'), 'Semua');
    expect(ratingFilterLabel('s'), 'Aman');
    expect(ratingFilterLabel('q'), 'Questionable');
    expect(ratingFilterLabel('e'), 'Explicit');
  });
}
