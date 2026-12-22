import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:reader_app/app/book_cover_cache.dart';
import 'package:reader_app/app/custom_cover_storage.dart';
import 'package:reader_app/app/providers.dart';

// Minimal valid 1x1 transparent PNG.
final Uint8List _validPng = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  ),
);

class _FakeCoverImages extends BookCoverImages {
  _FakeCoverImages({this.defaultCoverUrl, this.bytesByUrl = const {}});

  @override
  final String? defaultCoverUrl;
  final Map<String, Uint8List> bytesByUrl;

  @override
  Uint8List? peek(String url) => bytesByUrl[url];

  @override
  Future<Uint8List?> load(String url) async => bytesByUrl[url];

  @override
  int revisionFor(String url) => 0;
}

void main() {
  test('CustomCoverStorage enforces 3MB limit, real image validation, and dedupe', () async {
    final tempDir = await Directory.systemTemp.createTemp('custom_cover_test_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final storage = CustomCoverStorage(baseDirectory: () async => tempDir);

    // Valid PNG succeeds.
    final first = await storage.saveBytes(_validPng, fileName: 'my_cover.png');
    expect(await File(first.path).exists(), isTrue);

    // Identical bytes deduplicate to the same file.
    final second = await storage.saveBytes(_validPng, fileName: 'duplicate.png');
    expect(second.path, first.path);
    expect((await storage.listCovers()).length, 1);

    // Rejects renamed non-image bytes.
    expect(
      () => storage.saveBytes(
        Uint8List.fromList(utf8.encode('not actually a png image')),
        fileName: 'fake.png',
      ),
      throwsA(isA<CustomCoverException>()),
    );

    // Rejects oversized image (> 3 MB).
    final tooBig = Uint8List(CustomCoverStorage.maxBytes + 1);
    tooBig.setRange(0, _validPng.length, _validPng);
    expect(
      () => storage.saveBytes(tooBig, fileName: 'huge.png'),
      throwsA(
        isA<CustomCoverException>().having(
          (e) => e.message,
          'message',
          contains('3MB'),
        ),
      ),
    );

    // Rejects deleting files outside custom_covers_v1.
    final outside = File(p.join(tempDir.path, 'outside.png'));
    await outside.writeAsBytes(_validPng);
    expect(await storage.deleteCover(outside.path), isFalse);
    expect(await outside.exists(), isTrue);

    // Deletes managed cover cleanly.
    expect(await storage.deleteCover(first.path), isTrue);
    expect(await storage.listCovers(), isEmpty);
  });

  test('Book.effectiveCoverUrl and AppSettings unified cover persist properly', () {
    const book = Book(
      id: 'b1',
      title: '书名',
      author: '作者',
      mediaType: BookMediaType.text,
      coverUrl: 'https://example.com/original.jpg',
    );
    expect(book.effectiveCoverUrl, 'https://example.com/original.jpg');

    final overridden = book.copyWith(customCoverUrl: '/data/custom.png');
    expect(overridden.effectiveCoverUrl, '/data/custom.png');
    expect(overridden.hasCustomCover, isTrue);

    final restored = overridden.copyWith(clearCustomCover: true);
    expect(restored.effectiveCoverUrl, 'https://example.com/original.jpg');
    expect(restored.hasCustomCover, isFalse);

    const settings = AppSettings(
      useUnifiedCover: true,
      unifiedCoverPath: '/data/unified.png',
    );
    expect(settings.activeUnifiedCoverPath, '/data/unified.png');
    expect(settings.unifiedCoverApplyToUnadded, isFalse);

    final roundtrip = AppSettings.fromJson(settings.toJson());
    expect(roundtrip.useUnifiedCover, isTrue);
    expect(roundtrip.unifiedCoverPath, '/data/unified.png');
    expect(roundtrip.unifiedCoverApplyToUnadded, isFalse);
    expect(roundtrip.activeUnifiedCoverPath, '/data/unified.png');
    expect(
      AppSettings.fromJson(
        roundtrip.copyWith(unifiedCoverApplyToUnadded: true).toJson(),
      ).unifiedCoverApplyToUnadded,
      isTrue,
    );
    expect(
      roundtrip.copyWith(useUnifiedCover: false).activeUnifiedCoverPath,
      isNull,
    );
  });

  testWidgets('MinimalBookCover falls back to unified cover only when allowed and book has no cover', (tester) async {
    const unifiedPath = '/app/custom_covers_v1/unified.png';
    const customPath = '/app/custom_covers_v1/book_custom.png';
    final cache = _FakeCoverImages(
      defaultCoverUrl: unifiedPath,
      bytesByUrl: {
        unifiedPath: _validPng,
        customPath: _validPng,
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BookCoverImageScope(
          images: cache,
          child: const Row(
            children: [
              SizedBox(
                width: 80,
                height: 110,
                child: MinimalBookCover(
                  key: ValueKey('no-cover-book'),
                  title: '无封面',
                  author: '作者',
                  mediaLabel: 'TXT',
                ),
              ),
              SizedBox(
                width: 80,
                height: 110,
                child: MinimalBookCover(
                  key: ValueKey('discover-no-cover-book'),
                  title: '发现未入架',
                  author: '作者',
                  mediaLabel: '发现',
                  allowUnifiedCover: false,
                ),
              ),
              SizedBox(
                width: 80,
                height: 110,
                child: MinimalBookCover(
                  key: ValueKey('custom-cover-book'),
                  title: '单独封面',
                  author: '作者',
                  mediaLabel: 'TXT',
                  coverUrl: customPath,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('no-cover-book')),
        matching: find.byKey(const ValueKey(unifiedPath)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('discover-no-cover-book')),
        matching: find.byKey(const ValueKey(unifiedPath)),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('custom-cover-book')),
        matching: find.byKey(const ValueKey(customPath)),
      ),
      findsOneWidget,
    );
  });

  test('clearCustomCoverForPath clears matching book overrides in state', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    const targetPath = '/app/custom_covers_v1/deleted.png';
    const otherPath = '/app/custom_covers_v1/other.png';
    final booksNotifier = container.read(booksProvider.notifier);
    booksNotifier.addImportedBook(
      const Book(
        id: 'book-a',
        title: 'A',
        author: 'Author',
        mediaType: BookMediaType.text,
        coverUrl: 'https://example.com/a.jpg',
        customCoverUrl: targetPath,
      ),
    );
    booksNotifier.addImportedBook(
      const Book(
        id: 'book-b',
        title: 'B',
        author: 'Author',
        mediaType: BookMediaType.text,
        customCoverUrl: otherPath,
      ),
    );

    await booksNotifier.clearCustomCoverForPath(targetPath);
    final books = container.read(booksProvider);
    final bookA = books.firstWhere((b) => b.id == 'book-a');
    final bookB = books.firstWhere((b) => b.id == 'book-b');
    expect(bookA.customCoverUrl, isNull);
    expect(bookA.effectiveCoverUrl, 'https://example.com/a.jpg');
    expect(bookB.customCoverUrl, otherPath);
  });

  test('BookCoverCache memoizes missing local file failures until invalidated', () async {
    final tempDir = await Directory.systemTemp.createTemp('cover_cache_miss_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final missingPath = p.join(tempDir.path, 'cover.png');
    final cache = BookCoverCache(baseDirectory: () async => tempDir);
    addTearDown(cache.dispose);

    expect(await cache.load(missingPath), isNull);

    // Writing the file without invalidation should stay memoized as failed.
    await File(missingPath).writeAsBytes(_validPng);
    expect(await cache.load(missingPath), isNull);

    // Invalidating clears the failure entry and loads the new file.
    cache.invalidateLocal(missingPath);
    expect(await cache.load(missingPath), _validPng);
  });
}
