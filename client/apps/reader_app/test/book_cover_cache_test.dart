import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:core_storage/core_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:reader_app/app/book_cover_cache.dart';
import 'package:reader_app/app/cache_management.dart';

void main() {
  late Directory directory;
  const a = 'https://example.invalid/first.png';
  const b = 'https://example.invalid/second.png';
  late Uint8List first;
  late Uint8List second;

  setUpAll(() async {
    first = await _png(const ui.Color(0xFF184038));
    second = await _png(const ui.Color(0xFF83414A));
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('reading_re_covers_');
  });

  tearDown(() async {
    expect(p.basename(directory.path), startsWith('reading_re_covers_'));
    expect(p.isWithin(Directory.systemTemp.path, directory.path), isTrue);
    await directory.delete(recursive: true);
  });

  test(
    'local HTTP: concurrent reads, reload and restart hit the disk once',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var calls = 0;
      Uint8List? payload = first;
      final listener = server.listen((request) async {
        calls++;
        final bytes = payload;
        if (bytes == null) {
          request.response.statusCode = HttpStatus.notFound;
        } else {
          request.response
            ..headers.contentType = ContentType('image', 'png')
            ..add(bytes);
        }
        await request.response.close();
      });
      addTearDown(listener.cancel);
      final url = 'http://127.0.0.1:${server.port}/cover.png';
      var cache = BookCoverCache(baseDirectory: () async => directory);
      addTearDown(() => cache.dispose());
      final results = await Future.wait([
        cache.load(url),
        cache.load('$url#fragment'),
      ]);
      expect(results, everyElement(orderedEquals(first)));
      expect(calls, 1);
      expect(await cache.load(url), orderedEquals(first));

      cache.dispose();
      cache = BookCoverCache(baseDirectory: () async => directory);
      expect(await cache.load(url), orderedEquals(first));
      expect(calls, 1);

      payload = second;
      expect(await cache.refresh(url), isTrue);
      expect(await cache.load(url), orderedEquals(second));
      expect(cache.revisionFor(url), 1);
      expect(calls, 2);

      payload = Uint8List.fromList(utf8.encode('not an image'));
      expect(await cache.refresh(url), isFalse);
      expect(await cache.load(url), orderedEquals(second));
      expect(cache.revisionFor(url), 1);
      expect(calls, 3);
    },
  );

  test('failed first download is memoized until manual refresh', () async {
    var calls = 0;
    final cache = BookCoverCache(
      baseDirectory: () async => directory,
      download: (_) async => ++calls == 1 ? null : first,
    );
    addTearDown(cache.dispose);
    expect(await cache.load(a), isNull);
    expect(await cache.load(a), isNull);
    expect(await cache.load(''), isNull);
    expect(calls, 1);
    expect(await cache.refresh(a), isTrue);
    expect(await cache.load(a), orderedEquals(first));
    expect(calls, 2);
  });

  test('manual refresh racing uncached read finishes and wins', () async {
    var calls = 0;
    final cache = BookCoverCache(
      baseDirectory: () async => directory,
      download: (_) async => ++calls == 1 ? first : second,
    );
    addTearDown(cache.dispose);
    final load = cache.load(a);
    final refresh = cache.refresh(a);
    expect(cache.refresh(a), same(refresh));
    expect(await load, orderedEquals(first));
    expect(await refresh, isTrue);
    expect(await cache.load(a), orderedEquals(second));
    expect(calls, 2);
  });

  test(
    'cache management clears only managed covers and blocks late writers',
    () async {
      final started = Completer<void>();
      final finish = Completer<Uint8List?>();
      final cache = BookCoverCache(
        baseDirectory: () async => directory,
        download: (uri) async {
          if (uri.toString() == a) return first;
          started.complete();
          return finish.future;
        },
      );
      addTearDown(cache.dispose);
      expect(await cache.load(a), orderedEquals(first));
      final unrelated = File(
        p.join(directory.path, 'book_covers_v1', 'keep.txt'),
      );
      await unrelated.writeAsString('keep');
      TestWidgetsFlutterBinding.ensureInitialized();
      final manager = AppCacheManagement(
        chapters: InMemoryChapterRepository(),
        bookCovers: cache,
      );
      final imageRow = manager.categories.first;
      expect(await imageRow.measure!(), '${first.length * 2} B');
      final inFlight = cache.load(b);
      await started.future;
      expect(await imageRow.clear!(), '已清理图片缓存');
      finish.complete(second);
      expect(await inFlight, isNull);
      expect(await cache.sizeBytes(), 0);
      expect(cache.memorySizeBytes, 0);
      expect(await unrelated.readAsString(), 'keep');
    },
  );

  test(
    'hot covers reuse image bytes and bound the number of entries',
    () async {
      var directoryReads = 0;
      final cache = BookCoverCache(
        baseDirectory: () async {
          directoryReads++;
          return directory;
        },
        download: (_) async => first,
      );
      addTearDown(cache.dispose);
      final original = await cache.load(a);
      expect(directoryReads, 1);
      expect(await cache.load(a), same(original));
      expect(directoryReads, 1);
      for (var i = 0; i < 48; i++) {
        await cache.load('https://covers.example/other-$i.png');
      }
      expect(cache.memorySizeBytes, 48 * first.length);
      expect(await cache.load(a), isNot(same(original)));
      expect(cache.memorySizeBytes, 48 * first.length);
      expect(directoryReads, 50);
    },
  );

  test('disk cap evicts an older file, not the newly written image', () async {
    final cache = BookCoverCache(
      baseDirectory: () async => directory,
      maxCacheBytes: first.length > second.length
          ? first.length
          : second.length,
      download: (uri) async => uri.toString() == a ? first : second,
    );
    addTearDown(cache.dispose);
    expect(await cache.load(a), orderedEquals(first));
    expect(await cache.load(b), orderedEquals(second));
    expect(await cache.sizeBytes(), second.length);
    expect(await cache.load(b), orderedEquals(second));
  });

  test('peek returns hot bytes synchronously without async load', () async {
    final cache = BookCoverCache(
      baseDirectory: () async => directory,
      download: (_) async => first,
    );
    addTearDown(cache.dispose);
    expect(cache.peek(a), isNull);
    expect(await cache.load(a), orderedEquals(first));
    expect(cache.peek(a), orderedEquals(first));
    expect(cache.peek('$a#fragment'), orderedEquals(first));
  });
}

Future<Uint8List> _png(ui.Color color) async {
  final record = ui.PictureRecorder();
  ui.Canvas(record).drawColor(color, ui.BlendMode.src);
  final picture = record.endRecording();
  try {
    final image = await picture.toImage(4, 5);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}
