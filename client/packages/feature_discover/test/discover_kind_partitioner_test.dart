import 'package:core_domain/core_domain.dart';
import 'package:feature_discover/src/discover_kind_partitioner.dart';
import 'package:feature_discover/src/discover_models.dart';
import 'package:flutter_test/flutter_test.dart';

BookSource _source({
  String url = 'https://www.example.com',
  String name = '测试书源',
  BookSourceType type = BookSourceType.text,
  BookSourceFormat format = BookSourceFormat.legado,
  String? exploreUrl,
  String? loginUi,
  String variable = '',
  String? qysgHtml,
  String? jsLib,
  String? header,
}) => BookSource(
  url: url,
  name: name,
  type: type,
  format: format,
  exploreUrl: exploreUrl,
  loginUi: loginUi,
  variable: variable,
  qysgHtml: qysgHtml,
  jsLib: jsLib,
  header: header,
);

DiscoverSearchBook _book(String id) => DiscoverSearchBook(
  title: '书名$id',
  author: '作者$id',
  bookUrl: 'https://www.example.com/book/$id',
  sourceUrl: 'https://www.example.com',
  sourceName: '测试书源',
);

DiscoverPageSnapshot _snapshot(String id, {int page = 1, bool hasMore = true}) =>
    DiscoverPageSnapshot(
      books: <DiscoverSearchBook>[_book(id)],
      page: page,
      hasMore: hasMore,
    );

void main() {
  group('partitionExploreKinds', () {
    test('returns empty result when source is null or kinds list is empty', () {
      final source = _source();
      final fromNull = partitionExploreKinds(
        null,
        const <ExploreKind>[ExploreKind(title: '玄幻', url: '/xuanhuan')],
      );
      expect(fromNull.banners, isEmpty);
      expect(fromNull.actions, isEmpty);
      expect(fromNull.groups, isEmpty);

      final fromEmpty = partitionExploreKinds(source, const <ExploreKind>[]);
      expect(fromEmpty.banners, isEmpty);
      expect(fromEmpty.actions, isEmpty);
      expect(fromEmpty.groups, isEmpty);
    });

    test('separates spacers, interactive actions, and webview actions', () {
      final source = _source();
      final result = partitionExploreKinds(
        source,
        const <ExploreKind>[
          ExploreKind(title: '---'),
          ExploreKind(title: '线路', kindType: 'select', chars: <String>['A', 'B']),
          ExploreKind(title: '网页', url: 'https://www.example.com/web', type: 1),
          ExploreKind(title: '按钮', kindType: 'button', action: 'run()'),
          ExploreKind(title: '玄幻', url: '/xuanhuan'),
          ExploreKind(title: '───'),
        ],
      );

      expect(result.actions.map((e) => e.title), <String>['线路', '网页', '按钮']);
      expect(result.groups, hasLength(1));
      expect(result.groups.first.title, '');
      expect(result.groups.first.children.map((e) => e.title), <String>['玄幻']);
    });

    test('returns single untitled group for flat list without headers', () {
      final source = _source();
      final result = partitionExploreKinds(
        source,
        const <ExploreKind>[
          ExploreKind(title: '玄幻', url: '/xuanhuan'),
          ExploreKind(title: '都市', url: '/dushi'),
        ],
      );

      expect(result.banners, isEmpty);
      expect(result.actions, isEmpty);
      expect(result.groups, hasLength(1));
      expect(result.groups.first.title, '');
      expect(
        result.groups.first.children.map((e) => e.title),
        <String>['玄幻', '都市'],
      );
    });

    test('groups browse items under section headers', () {
      final source = _source();
      final result = partitionExploreKinds(
        source,
        const <ExploreKind>[
          ExploreKind(title: '热榜', url: '/hot'),
          ExploreKind(title: '男频\n频道'),
          ExploreKind(title: '玄幻', url: '/male/xuanhuan'),
          ExploreKind(title: '仙侠', url: '/male/xianxia'),
          ExploreKind(title: '女频'),
          ExploreKind(title: '言情', url: '/female/yanqing'),
        ],
      );

      expect(result.banners, isEmpty);
      expect(result.groups.map((g) => g.title), <String>['默认', '男频 频道', '女频']);
      expect(result.groups[0].children.map((e) => e.title), <String>['热榜']);
      expect(
        result.groups[1].children.map((e) => e.title),
        <String>['玄幻', '仙侠'],
      );
      expect(result.groups[2].children.map((e) => e.title), <String>['言情']);
    });

    test('captures banners skipping 书库 and capping at 2', () {
      final source = _source();
      final result = partitionExploreKinds(
        source,
        const <ExploreKind>[
          ExploreKind(title: '===书库==='),
          ExploreKind(title: '---公告一---'),
          ExploreKind(title: '──公告二──'),
          ExploreKind(title: '***公告三***'),
          ExploreKind(title: '分类'),
          ExploreKind(title: '科幻', url: '/scifi'),
          ExploreKind(title: '===尾部公告==='),
        ],
      );

      expect(result.banners, <String>['---公告一---', '──公告二──']);
      expect(result.groups, hasLength(1));
      expect(result.groups.first.title, '分类');
      expect(result.groups.first.children.map((e) => e.title), <String>['科幻']);
    });
  });

  group('computeDiscoverSourceKey', () {
    test('is stable for identical sources', () {
      final a = _source(
        exploreUrl: '玄幻::/xuanhuan',
        variable: '{"page":1}',
        qysgHtml: '<html><body>hello</body></html>',
        jsLib: 'function f() { return 1; }',
        header: '{"User-Agent":"Test"}',
      );
      final b = _source(
        exploreUrl: '玄幻::/xuanhuan',
        variable: '{"page":1}',
        qysgHtml: '<html><body>hello</body></html>',
        jsLib: 'function f() { return 1; }',
        header: '{"User-Agent":"Test"}',
      );

      expect(computeDiscoverSourceKey(a), computeDiscoverSourceKey(b));
    });

    test('changes when qysgHtml, variable, exploreUrl, or url changes', () {
      final base = _source(
        url: 'https://a.example.com',
        exploreUrl: '玄幻::/xuanhuan',
        variable: '{"k":"v1"}',
        qysgHtml: '<html>v1</html>',
      );
      final baseKey = computeDiscoverSourceKey(base);

      expect(
        computeDiscoverSourceKey(_source(
          url: 'https://b.example.com',
          exploreUrl: '玄幻::/xuanhuan',
          variable: '{"k":"v1"}',
          qysgHtml: '<html>v1</html>',
        )),
        isNot(baseKey),
      );
      expect(
        computeDiscoverSourceKey(_source(
          url: 'https://a.example.com',
          exploreUrl: '都市::/dushi',
          variable: '{"k":"v1"}',
          qysgHtml: '<html>v1</html>',
        )),
        isNot(baseKey),
      );
      expect(
        computeDiscoverSourceKey(_source(
          url: 'https://a.example.com',
          exploreUrl: '玄幻::/xuanhuan',
          variable: '{"k":"v2"}',
          qysgHtml: '<html>v1</html>',
        )),
        isNot(baseKey),
      );
      expect(
        computeDiscoverSourceKey(_source(
          url: 'https://a.example.com',
          exploreUrl: '玄幻::/xuanhuan',
          variable: '{"k":"v1"}',
          qysgHtml: '<html>v2</html>',
        )),
        isNot(baseKey),
      );
    });
  });

  group('decodeDiscoverVariableMap & decodeDiscoverVariableStrings', () {
    test('decodes valid JSON object and filters null values for strings', () {
      const raw = ' {"host":"example.com","count":20,"flag":true,"empty":null} ';

      expect(decodeDiscoverVariableMap(raw), <String, Object?>{
        'host': 'example.com',
        'count': 20,
        'flag': true,
        'empty': null,
      });
      expect(decodeDiscoverVariableStrings(raw), <String, String>{
        'host': 'example.com',
        'count': '20',
        'flag': 'true',
      });
    });

    test('returns empty map for non-object or invalid JSON', () {
      for (final raw in <String>['', '   ', '["a","b"]', '123', '{broken']) {
        expect(decodeDiscoverVariableMap(raw), isEmpty);
        expect(decodeDiscoverVariableStrings(raw), isEmpty);
      }
    });
  });

  group('formatDiscoverActionLabel', () {
    test('shortens URL default values to host', () {
      const kind = ExploreKind(
        title: '线路',
        kindType: 'select',
        defaultValue: 'https://api.example.com/v1/list?page=1',
        chars: <String>['https://api.example.com/v1/list?page=1'],
      );
      expect(formatDiscoverActionLabel(kind), '线路: api.example.com');
    });

    test('truncates values longer than 16 characters with ellipsis', () {
      const kind = ExploreKind(
        title: '搜索词',
        kindType: 'text',
        defaultValue: '12345678901234567',
      );
      expect(formatDiscoverActionLabel(kind), '搜索词: 123456789012345…');
    });

    test('returns clean title or fallback for plain buttons', () {
      expect(
        formatDiscoverActionLabel(
          const ExploreKind(title: '签到\n领币', kindType: 'button'),
        ),
        '签到 领币',
      );
      expect(
        formatDiscoverActionLabel(
          const ExploreKind(title: '   ', kindType: 'button'),
        ),
        '操作',
      );
    });
  });

  group('helper utilities', () {
    test('currentExploreKind clamps indices safely', () {
      const groups = <ExplorePrimaryGroup>[
        ExplorePrimaryGroup(
          title: 'A',
          children: <ExploreKind>[
            ExploreKind(title: 'A1', url: '/a1'),
            ExploreKind(title: 'A2', url: '/a2'),
          ],
        ),
        ExplorePrimaryGroup(
          title: 'B',
          children: <ExploreKind>[
            ExploreKind(title: 'B1', url: '/b1'),
          ],
        ),
      ];

      expect(currentExploreKind(const <ExplorePrimaryGroup>[], 0, 0), isNull);
      expect(currentExploreKind(groups, -1, -5)?.title, 'A1');
      expect(currentExploreKind(groups, 99, 99)?.title, 'B1');
    });

    test('countBrowseableKinds counts only browseable items', () {
      expect(countBrowseableKinds(null), 0);
      expect(
        countBrowseableKinds(const <ExploreKind>[
          ExploreKind(title: '玄幻', url: '/xuanhuan'),
          ExploreKind(title: '---'),
          ExploreKind(title: '分类标题'),
          ExploreKind(title: '网页', url: '/web', type: 1),
          ExploreKind(title: '都市', url: '/dushi'),
        ]),
        2,
      );
    });

    test('resolveDiscoverHttpUrl, media label, and clean host', () {
      final source = _source(
        url: 'https://www.example.com/root/',
        type: BookSourceType.manga,
      );
      expect(resolveDiscoverHttpUrl(source, 'sub/page'), 'https://www.example.com/root/sub/page');
      expect(resolveDiscoverHttpUrl(source, 'http://other.test/a'), 'http://other.test/a');
      expect(discoverSourceMediaLabel(source), '漫画');
      expect(discoverSourceCleanHost(source), 'example.com');
    });
  });

  group('DiscoverSnapshotCache', () {
    test('evicts least recently used entry past maxEntries', () {
      final cache = DiscoverSnapshotCache(maxEntries: 3);
      cache.put('s1', '/1', _snapshot('1'));
      cache.put('s1', '/2', _snapshot('2'));
      cache.put('s1', '/3', _snapshot('3'));

      // Touch /1 so /2 becomes the least recently used entry.
      expect(cache.get('s1', '/1')?.books.first.title, '书名1');

      cache.put('s1', '/4', _snapshot('4'));

      expect(cache.length, 3);
      expect(cache.get('s1', '/2'), isNull);
      expect(cache.get('s1', '/1'), isNotNull);
      expect(cache.get('s1', '/3'), isNotNull);
      expect(cache.get('s1', '/4'), isNotNull);
    });

    test('updateScrollOffset updates existing snapshot and ignores missing keys', () {
      final cache = DiscoverSnapshotCache();
      cache.put('s1', '/1', _snapshot('1', page: 2, hasMore: false));
      cache.updateScrollOffset('s1', '/1', 240.5);
      cache.updateScrollOffset('s1', '/missing', 100);

      final updated = cache.get('s1', '/1');
      expect(updated, isNotNull);
      expect(updated!.scrollOffset, 240.5);
      expect(updated.page, 2);
      expect(updated.hasMore, isFalse);
      expect(cache.get('s1', '/missing'), isNull);
    });

    test('removeForSource and clear remove expected entries', () {
      final cache = DiscoverSnapshotCache();
      cache.put('s1', '/1', _snapshot('1'));
      cache.put('s1', '/2', _snapshot('2'));
      cache.put('s2', '/1', _snapshot('3'));

      cache.removeForSource('s1');
      expect(cache.get('s1', '/1'), isNull);
      expect(cache.get('s1', '/2'), isNull);
      expect(cache.get('s2', '/1'), isNotNull);

      cache.clear();
      expect(cache.length, 0);
      expect(cache.get('s2', '/1'), isNull);
    });
  });
}
