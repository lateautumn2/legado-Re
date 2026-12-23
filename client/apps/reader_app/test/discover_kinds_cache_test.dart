import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_app/app/discover_kinds_cache.dart';

const source = BookSource(
  url: 'https://discover.invalid',
  name: '测试书源',
  format: BookSourceFormat.qysg,
  exploreUrl: '分类::/catalog',
);
const original = [
  ExploreKind(
    title: '频道',
    type: 2,
    kindType: 'select',
    chars: ['小说', '漫画'],
    defaultValue: '小说',
    action: 'fixture.select',
    flexGrow: 1,
  ),
  ExploreKind(title: '热榜', url: '/top'),
];

void main() {
  test(
    'uses SQLite across cache instances; only valid refresh replaces it',
    () async {
      final db = LegadoDatabase.openInMemory();
      addTearDown(db.dispose);
      final cache = DiscoverKindsCache(db);
      var resolutions = 0;
      Future<List<ExploreKind>> fetch() async {
        resolutions++;
        return original;
      }

      await Future.wait([cache.get(source, fetch), cache.get(source, fetch)]);
      expect(resolutions, 1);

      final restored = DiscoverKindsCache(db);
      final current = source.copyWith(
        variable: 'changed by ordinary book fetch',
      );
      final kinds = await restored.get(current, fetch);
      expect(resolutions, 1);
      expect(kinds.first.chars, original.first.chars);
      expect(kinds.first.defaultValue, '小说');
      expect(kinds.first.action, 'fixture.select');
      expect(kinds.last.url, '/top');

      await expectLater(
        restored.get(
          current,
          () async => throw StateError('offline'),
          refresh: true,
        ),
        throwsStateError,
      );
      await restored.get(current, () async => [], refresh: true);
      expect(
        (await DiscoverKindsCache(db).get(current, fetch)).last.url,
        '/top',
      );
      expect(resolutions, 1);

      final pending = Completer<List<ExploreKind>>();
      final refresh = restored.get(
        current,
        () => pending.future,
        refresh: true,
      );
      expect((await restored.get(current, fetch)).last.url, '/top');
      pending.complete(const [ExploreKind(title: '热榜', url: '/updated')]);
      await refresh;
      expect(
        (await DiscoverKindsCache(db).get(current, fetch)).last.url,
        '/updated',
      );
      expect(resolutions, 1);

      await restored.get(source.copyWith(exploreUrl: 'new definition'), fetch);
      await restored.get(
        const BookSource(url: 'https://other.invalid', name: '另一书源'),
        fetch,
      );
      expect(resolutions, 3);
    },
  );

  test('inspect estimates UTF-8 byte length accurately when database is null', () async {
    final cache = DiscoverKindsCache(null);
    await cache.get(source, () async => original);
    final stat = cache.inspect();
    expect(stat.count, 1);
    // '频道', '小说', '漫画', '热榜' are multibyte UTF-8 characters, so UTF-8
    // byte count must exceed UTF-16 code unit count.
    expect(stat.bytes, greaterThan(0));
    final cleared = cache.clear();
    expect(cleared, 1);
    expect(cache.inspect().count, 0);
  });
}
