import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/book_reader_page.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/providers.dart';

const _book = Book(
  id: 'motion-book',
  title: '天光与书页',
  author: '测试作者',
  mediaType: BookMediaType.text,
  isLocal: true,
);

const _chapter = BookChapter(
  id: 'motion-chapter',
  bookId: 'motion-book',
  title: '夜读',
  content: '真实阅读器正文，用来检查过渡之后没有重新挂载或丢失章节。',
  index: 0,
  url: '',
);

final _hinge = find.byKey(const ValueKey('reader-book-hinge'));
final _paper = find.byKey(const ValueKey('reader-book-paper'));
final _reader = find.byType(ReaderScreen);

Future<void> _open(
  WidgetTester tester, {
  bool animation = true,
  bool reduced = false,
  BookshelfLayout layout = BookshelfLayout.grid,
  List<Book> books = const [_book],
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reduced);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        bookRepositoryProvider.overrideWithValue(
          InMemoryBookRepository(initialBooks: books),
        ),
        initialSettingsProvider.overrideWithValue(
          AppSettings(
            bookshelfLayout: layout,
            libraryReading: LibraryReadingSettings(openAnimation: animation),
          ),
        ),
        chapterRepositoryProvider.overrideWithValue(
          InMemoryChapterRepository(
            initialChapters: {
              _book.id: const [_chapter],
            },
          ),
        ),
      ],
      child: const LegadoApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(_book.title).first);
  await tester.pump();
}

double _coverRotation(WidgetTester tester) =>
    tester.widget<Transform>(_hinge).transform.entry(0, 0);

double _paperScale(WidgetTester tester) =>
    tester.widget<Transform>(_paper).transform.entry(0, 0);

Future<Object?> _back(
  WidgetTester tester,
  String event, [
  double? progress,
]) async {
  const codec = StandardMethodCodec();
  Object? result;
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.backGesture.name,
    codec.encodeMethodCall(
      MethodCall(
        event,
        progress == null
            ? null
            : {
                'touchOffset': [0.0, 400.0],
                'progress': progress,
                'swipeEdge': 0,
              },
      ),
    ),
    (data) => result = data == null ? null : codec.decodeEnvelope(data),
  );
  return result;
}

void _expectCoverVisible(WidgetTester tester) {
  final restored = find
      .descendant(
        of: find.byType(BookshelfScreen),
        matching: find.byType(MinimalBookCover),
      )
      .first;
  expect(
    tester
        .widget<Opacity>(
          find.ancestor(of: restored, matching: find.byType(Opacity)).first,
        )
        .opacity,
    1,
  );
}

void main() {
  testWidgets('列表从第二本封面打开，最近阅读排序后返回第一本', (tester) async {
    await _open(
      tester,
      layout: BookshelfLayout.list,
      books: [
        _book.copyWith(id: 'other', title: '另一本书', lastReadAtEpochMs: 1),
        _book,
      ],
    );
    await tester.pump(const Duration(milliseconds: 1));
    final covers = find.descendant(
      of: find.byType(BookshelfScreen),
      matching: find.byType(MinimalBookCover),
    );
    final start = tester.getTopLeft(covers.last);
    expect(tester.getTopLeft(_hinge), within(distance: 2, from: start));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 340));
    expect(
      tester.getTopLeft(_hinge),
      within(distance: 5, from: tester.getTopLeft(covers.first)),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<MinimalBookCover>(covers.first).title, _book.title);
    _expectCoverVisible(tester);
  });

  testWidgets('大字体下阅读菜单互不遮挡，窄屏导航保留完整语义', (tester) async {
    await _open(tester);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(160, 320));
    await tester.pumpAndSettle();
    expect(
      tester.getBottomRight(find.byType(ReaderRightEdgeDock)).dy,
      lessThan(tester.getTopRight(find.byType(ReaderBottomDock)).dy),
    );
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    final label = tester.widget<Text>(find.text('统计'));
    expect(label.semanticsLabel, '阅读统计');
    expect(tester.takeException(), isNull);
  });

  testWidgets('书架开合：放大与翻开、缩小与合盖始终并行', (tester) async {
    await _open(tester);
    await tester.pump(const Duration(milliseconds: 1));
    final source = find
        .descendant(
          of: find.byType(BookshelfScreen),
          matching: find.byType(MinimalBookCover),
        )
        .first;
    expect(
      tester.getTopLeft(_hinge),
      within(distance: 2, from: tester.getTopLeft(source)),
    );
    await tester.pump(const Duration(milliseconds: 125));
    expect(
      tester
          .widget<Opacity>(
            find.ancestor(of: source, matching: find.byType(Opacity)).first,
          )
          .opacity,
      0,
    );
    expect(_hinge, findsOneWidget);
    final initialWidth = tester.getSize(_hinge).width;
    final initialRotation = _coverRotation(tester);
    expect(initialRotation, inExclusiveRange(0, 1));

    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.getSize(_hinge).width, greaterThan(initialWidth));
    final middleRotation = _coverRotation(tester);
    expect(middleRotation, lessThan(initialRotation));
    final state = tester.state(_reader);

    await tester.pump(const Duration(milliseconds: 120));
    expect(_coverRotation(tester), lessThan(middleRotation));
    expect(tester.getSize(_hinge).width, greaterThan(initialWidth * 1.7));
    expect(_paperScale(tester), greaterThan(.84));
    await tester.pumpAndSettle();
    expect(_hinge, findsNothing);
    expect(_paperScale(tester), 1);
    expect(tester.state(_reader), same(state));
    final route = ModalRoute.of(tester.element(_reader));
    expect(route?.transitionDuration, BookReaderPage.openDuration);

    await tester.tapAt(const Offset(200, 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('返回'));
    await tester.pump();

    await tester.pump(const Duration(milliseconds: 70));
    final initialScale = _paperScale(tester);
    final initialFold = _coverRotation(tester);
    expect(initialScale, inExclusiveRange(.5, 1));
    expect(initialFold, inExclusiveRange(0, .25));

    await tester.pump(const Duration(milliseconds: 120));
    final middleScale = _paperScale(tester);
    final middleFold = _coverRotation(tester);
    expect(middleScale, lessThan(initialScale));
    expect(middleFold, greaterThan(initialFold));

    await tester.pump(const Duration(milliseconds: 100));
    expect(_paperScale(tester), lessThan(middleScale));
    expect(_coverRotation(tester), greaterThan(middleFold));

    await tester.pumpAndSettle();
    expect(_reader, findsNothing);
    expect(find.byType(BookshelfScreen), findsOneWidget);
    _expectCoverVisible(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android 预测返回可取消，确认时继续合盖而不是跳回全屏', (tester) async {
    final savedPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = savedPlatform);
    await _open(tester);
    await tester.pumpAndSettle();
    final state = tester.state(_reader);
    expect(await _back(tester, 'startBackGesture', 0), isTrue);
    await _back(tester, 'updateBackGestureProgress', .38);
    await tester.pump();
    expect(_paperScale(tester), lessThan(.94));
    await _back(tester, 'cancelBackGesture');
    await tester.pumpAndSettle();
    expect(tester.state(_reader), same(state));
    expect(_paperScale(tester), 1);

    expect(await _back(tester, 'startBackGesture', 0), isTrue);
    await _back(tester, 'updateBackGestureProgress', .45);
    await tester.pump();
    final preCommit = _paperScale(tester);
    await _back(tester, 'commitBackGesture');
    await tester.pump();
    expect(_paperScale(tester), lessThanOrEqualTo(preCommit + .001));
    await tester.pumpAndSettle();
    expect(_reader, findsNothing);
    expect(find.byType(BookshelfScreen), findsOneWidget);
    _expectCoverVisible(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android 浮层在上方时，阅读器不拦截返回手势', (tester) async {
    final savedPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = savedPlatform);
    await _open(tester);
    await tester.pumpAndSettle();
    final state = tester.state(_reader);
    unawaited(
      showDialog<void>(
        context: tester.element(_reader),
        builder: (_) => const AlertDialog(title: Text('测试浮层')),
      ),
    );
    await tester.pumpAndSettle();
    expect(await _back(tester, 'startBackGesture', 0), isFalse);
    expect(tester.takeException(), isNull);
    await _back(tester, 'commitBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('测试浮层'), findsNothing);
    expect(tester.state(_reader), same(state));
    expect(_paperScale(tester), 1);
  });

  testWidgets('iOS 保留左边缘返回，离开时以当前书本画面继续', (tester) async {
    final savedPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = savedPlatform);
    await _open(tester);
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(const Offset(4, 310));
    await drag.moveBy(const Offset(30, 0));
    await tester.pump(const Duration(milliseconds: 80));
    await drag.moveBy(const Offset(238, 0));
    await tester.pump(const Duration(milliseconds: 60));
    expect(_paperScale(tester), lessThan(.94));
    await drag.up();
    await tester.pumpAndSettle();
    expect(_reader, findsNothing);
    expect(find.byType(BookshelfScreen), findsOneWidget);
    _expectCoverVisible(tester);
    expect(tester.takeException(), isNull);
  });

  for (final reduced in [false, true]) {
    testWidgets('系统或应用关闭动态时立即打开和返回：$reduced', (tester) async {
      await _open(tester, animation: reduced, reduced: reduced);
      await tester.pumpAndSettle();
      expect(_reader, findsOneWidget);
      expect(_hinge, findsNothing);
      expect(
        ModalRoute.of(tester.element(_reader))?.transitionDuration,
        Duration.zero,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_reader, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('打开动画期间封面保持固定尺寸缓存且延迟系统栏与进度更新', (tester) async {
    final savedPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = savedPlatform);

    final systemUiModes = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
            systemUiModes.add(call.arguments as String);
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    late ProviderContainer container;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bookRepositoryProvider.overrideWithValue(
            InMemoryBookRepository(initialBooks: const [_book]),
          ),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(
              libraryReading: LibraryReadingSettings(openAnimation: true),
              reader: ReaderSettings(hideStatusBar: true),
            ),
          ),
          chapterRepositoryProvider.overrideWithValue(
            InMemoryChapterRepository(
              initialChapters: {
                _book.id: const [_chapter],
              },
            ),
          ),
        ],
        child: Builder(
          builder: (context) {
            container = ProviderScope.containerOf(context);
            return const LegadoApp();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final initialLastRead = container
        .read(booksProvider)
        .single
        .lastReadAtEpochMs;

    await tester.tap(find.text(_book.title).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 125));

    final hingeCover = find.descendant(
      of: _hinge,
      matching: find.byType(MinimalBookCover),
    );
    expect(hingeCover, findsOneWidget);
    final fixedCoverSize = tester.getSize(hingeCover);
    final firstHingeWidth = tester.getSize(_hinge).width;

    // Mid-animation: hinge scales up, but inner cover layout size stays fixed
    // inside RepaintBoundary and neither status bar nor bookshelf updates yet.
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.getSize(_hinge).width, greaterThan(firstHingeWidth));
    expect(tester.getSize(hingeCover), fixedCoverSize);
    expect(systemUiModes, isEmpty);
    expect(
      container.read(booksProvider).single.lastReadAtEpochMs,
      initialLastRead,
    );

    await tester.pumpAndSettle();
    expect(systemUiModes, contains('SystemUiMode.immersiveSticky'));
    expect(
      container.read(booksProvider).single.lastReadAtEpochMs,
      greaterThan(initialLastRead),
    );
  });
}
