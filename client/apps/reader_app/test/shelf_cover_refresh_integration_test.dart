import 'dart:typed_data';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/book_cover_cache.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/providers.dart';

const _url = 'https://covers.example.invalid/one.png';
const _book = Book(
  id: 'cover-book',
  title: '一册在线书',
  author: '',
  coverUrl: _url,
  mediaType: BookMediaType.text,
);

class _CoverCacheSpy extends BookCoverCache {
  _CoverCacheSpy(this.result);

  final bool result;
  final loaded = <String>[];
  final refreshed = <String>[];

  @override
  Future<Uint8List?> load(String url) async {
    loaded.add(url);
    return null;
  }

  @override
  Future<bool> refresh(String url) async {
    refreshed.add(url);
    return result;
  }
}

void main() {
  for (final succeeds in [true, false]) {
    testWidgets(
      'shelf routes manual cover refresh to the app cache ($succeeds)',
      (tester) async {
        tester.view.physicalSize = const Size(420, 880);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final cache = _CoverCacheSpy(succeeds);
        addTearDown(cache.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              initialBooksProvider.overrideWithValue(const [_book]),
              bookCoverCacheProvider.overrideWithValue(cache),
            ],
            child: const LegadoApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(cache.loaded, contains(_url));
        expect(cache.refreshed, isEmpty);
        final cover = find
            .byWidgetPredicate(
              (w) => w is MinimalBookCover && w.title == _book.title,
            )
            .hitTestable()
            .first;
        await tester.longPress(cover);
        await tester.pumpAndSettle();
        final refresh = find.text('刷新封面');
        expect(refresh, findsOneWidget);
        expect(cache.refreshed, isEmpty);
        await tester.ensureVisible(refresh);
        await tester.tap(refresh);
        await tester.pumpAndSettle();
        expect(cache.refreshed, [_url]);
        expect(find.text(succeeds ? '封面已刷新' : '刷新封面失败，已保留原封面'), findsOneWidget);
        expect(find.byType(MinimalBookCover), findsWidgets);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }
}
