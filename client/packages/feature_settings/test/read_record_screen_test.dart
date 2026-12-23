import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('switch section order and open a book from all recent records', (
    tester,
  ) async {
    final now = DateTime.now();
    var heatmapFirst = true;
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, update) => ReadRecordScreen(
              bookRecords: [
                ReadRecord(
                  bookId: 'b',
                  bookTitle: '夜读',
                  author: '清秋',
                  readTimeMs: 120000,
                  lastReadAtEpochMs: now.millisecondsSinceEpoch,
                ),
              ],
              chapterTitles: const {'b': '第三章'},
              dailyRecords: [
                for (final offset in [0, 1])
                  ReadRecordDaily(
                    date: DateTime.utc(
                      now.year,
                      now.month,
                      now.day - offset,
                    ).toIso8601String().substring(0, 10),
                    readTimeMs: 60000,
                  ),
              ],
              dailyGoalMinutes: 30,
              heatmapFirst: heatmapFirst,
              onHeatmapFirstChanged: (value) =>
                  update(() => heatmapFirst = value),
              onChangeDailyGoal: (_) {},
              onClearRecords: () async {},
              onLoadBookSessions: (_) async => const [],
              onDeleteBookRecord: (_) async {},
              onOpenBook: opened.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2天'), findsOneWidget);
    await tester.tap(find.byTooltip('阅读记录菜单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('最近阅读置顶'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('阅读热力图'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('夜读', skipOffstage: false).first).dy,
      lessThan(tester.getTopLeft(find.text('阅读热力图')).dy),
    );
    await tester.scrollUntilVisible(
      find.text('全部'),
      -160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    final carousel = find.byKey(const ValueKey('recent-reading-carousel'));
    expect(
      find.descendant(of: carousel, matching: find.byType(Text)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: carousel, matching: find.byType(MinimalBookCover)),
      findsOneWidget,
    );
    expect(find.text('第三章'), findsNothing);
    expect(find.text('清秋'), findsNothing);
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(find.text('全部最近阅读'), findsOneWidget);
    expect(find.text('第三章'), findsOneWidget);
    expect(find.text('清秋'), findsOneWidget);
    expect(find.text('累计阅读 2分钟'), findsOneWidget);
    expect(find.textContaining('今天 '), findsOneWidget);
    await tester.tap(find.text('夜读').last);
    await tester.pumpAndSettle();
    expect(opened, ['b']);
  });

  testWidgets(
    'recent books display covers and delete only a confirmed record',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const first = ReadRecord(
        bookId: 'one',
        bookTitle: '山色有无中',
        author: '清秋',
        coverUrl: 'https://example.test/cover.jpg',
        readTimeMs: 120000,
        lastReadAtEpochMs: 1797048000000,
      );
      final records = [
        first,
        for (var i = 0; i < 100; i++)
          ReadRecord(
            bookId: 'book-$i',
            bookTitle: '其他第 $i 本',
            author: '',
            readTimeMs: 30000,
            lastReadAtEpochMs: 1797048000000 - i - 1,
          ),
      ];
      final opened = <String>[];
      final deleted = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => ReadRecordScreen(
                bookRecords: records.toList(),
                localBookIds: const {'one'},
                dailyRecords: const [],
                dailyGoalMinutes: 30,
                onChangeDailyGoal: (_) {},
                onClearRecords: () async {},
                onOpenBook: opened.add,
                onLoadBookSessions: (id) async {
                  expect(id, 'one');
                  return [
                    ReadSession(
                      startedAtEpochMs: DateTime(
                        2026,
                        11,
                        13,
                        15,
                        30,
                      ).millisecondsSinceEpoch,
                      durationMs: 120000,
                    ),
                    ReadSession(
                      startedAtEpochMs: DateTime(
                        2026,
                        11,
                        12,
                        20,
                        15,
                      ).millisecondsSinceEpoch,
                      durationMs: 60000,
                    ),
                  ];
                },
                onDeleteBookRecord: (id) async {
                  deleted.add(id);
                  setState(
                    () => records.removeWhere((item) => item.bookId == id),
                  );
                },
              ),
            ),
          ),
        ),
      );
      final firstCard = find.byKey(const ValueKey('open-reading-record-one'));
      final carousel = find.byKey(const ValueKey('recent-reading-carousel'));
      await tester.scrollUntilVisible(
        firstCard,
        130,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester.widget<ListView>(carousel).scrollDirection,
        Axis.horizontal,
      );
      final cover = tester.widget<MinimalBookCover>(
        find.byType(MinimalBookCover).first,
      );
      expect(cover.coverUrl, first.coverUrl);
      expect(cover.local, isTrue);
      expect(find.text('清秋'), findsNothing);
      expect(
        find.descendant(of: firstCard, matching: find.text('2分钟')),
        findsNothing,
      );
      expect(find.text('其他第 90 本'), findsNothing);
      final horizontal = find.descendant(
        of: carousel,
        matching: find.byType(Scrollable),
      );
      final laterCard = find.byKey(
        const ValueKey('open-reading-record-book-6'),
      );
      await tester.scrollUntilVisible(laterCard, 140, scrollable: horizontal);
      await tester.pumpAndSettle();
      expect(laterCard.hitTestable(), findsOneWidget);
      expect(firstCard.hitTestable(), findsNothing);
      await tester.scrollUntilVisible(firstCard, -140, scrollable: horizontal);
      await tester.pumpAndSettle();
      await tester.tap(firstCard);
      await tester.pumpAndSettle();
      expect(opened, ['one']);

      await tester.longPress(firstCard);
      await tester.pumpAndSettle();
      expect(find.text('删除阅读记录'), findsNothing);
      await tester.tap(find.text('查看阅读记录'));
      await tester.pumpAndSettle();
      expect(find.text('2026-11-13 15:30'), findsOneWidget);
      expect(find.text('2026-11-12 20:15'), findsOneWidget);
      expect(find.text('2分钟'), findsWidgets);
      expect(find.text('1分钟'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.longPress(firstCard);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(deleted, isEmpty);
      expect(firstCard, findsOneWidget);

      await tester.longPress(firstCard);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('删除阅读记录'), findsOneWidget);
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(deleted, ['one']);
      expect(firstCard, findsNothing);
      expect(find.text('其他第 0 本').first, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  for (final (width, scale) in [(320.0, 1.0), (360.0, 1.8), (960.0, 1.0)]) {
    testWidgets(
      'overview and cover shelf stay legible at width $width, scale $scale',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final now = DateTime.now();
        final date = now.toIso8601String().substring(0, 10);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(splashFactory: NoSplash.splashFactory),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: ReadRecordScreen(
                bookRecords: List.generate(
                  8,
                  (index) => ReadRecord(
                    bookId: '$index',
                    bookTitle: '示例小说 $index',
                    author: index.isEven ? '示例作者' : '',
                    readTimeMs: 720000,
                    lastReadAtEpochMs: now.millisecondsSinceEpoch,
                  ),
                ),
                dailyRecords: [ReadRecordDaily(date: date, readTimeMs: 720000)],
                dailyGoalMinutes: 30,
                onChangeDailyGoal: (_) {},
                onClearRecords: () async {},
                onLoadBookSessions: (_) async => const [],
                onDeleteBookRecord: (_) async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final overview = find.byKey(const ValueKey('reading-overview'));
        final progress = find.descendant(
          of: overview,
          matching: find.byType(LinearProgressIndicator),
        );
        expect(tester.widget<LinearProgressIndicator>(progress).value, .4);
        final shelf = find.byKey(
          const ValueKey('recent-reading-carousel'),
          skipOffstage: false,
        );
        expect(
          tester.getTopLeft(shelf).dy,
          greaterThan(tester.getBottomLeft(overview).dy),
        );
        expect(
          tester.getTopLeft(find.text('阅读热力图')).dy,
          lessThan(tester.getTopLeft(shelf).dy),
        );
        expect(find.text('本周阅读'), findsOneWidget);
        expect(find.text('累计阅读'), findsOneWidget);
        expect(find.text('连续阅读'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('reading ranking sits below recent reading and shows top 5 by duration', (
    tester,
  ) async {
    final opened = <String>[];
    final records = <ReadRecord>[
      const ReadRecord(
        bookId: 'zero',
        bookTitle: '未读时长书籍',
        author: '',
        readTimeMs: 0,
        lastReadAtEpochMs: 1797048000000,
      ),
      for (var i = 1; i <= 7; i++)
        ReadRecord(
          bookId: 'b$i',
          bookTitle: '排行书籍 $i',
          author: '',
          readTimeMs: i * 600000, // 10m .. 70m
          lastReadAtEpochMs: 1797048000000 - i,
        ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: Scaffold(
          body: ReadRecordScreen(
            bookRecords: records,
            dailyRecords: const <ReadRecordDaily>[],
            dailyGoalMinutes: 30,
            onChangeDailyGoal: (_) {},
            onClearRecords: () async {},
            onDeleteBookRecord: (_) async {},
            onLoadBookSessions: (_) async => const <ReadSession>[],
            onOpenBook: opened.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final recent = find.byKey(
      const ValueKey('recent-reading-carousel'),
      skipOffstage: false,
    );
    final ranking = find.byKey(const ValueKey('reading-ranking-card'));
    await tester.scrollUntilVisible(
      ranking,
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('阅读排行'), findsOneWidget);
    expect(
      tester.getTopLeft(ranking).dy,
      greaterThan(tester.getBottomLeft(recent).dy),
    );

    // Top 5 descending: b7 (70m), b6 (60m), b5 (50m), b4 (40m), b3 (30m)
    expect(find.byKey(const ValueKey('reading-rank-1-b7')), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-rank-2-b6')), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-rank-3-b5')), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-rank-4-b4')), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-rank-5-b3')), findsOneWidget);
    // 6th, 7th, and zero-duration entries are excluded.
    expect(find.byKey(const ValueKey('reading-rank-6-b2')), findsNothing);
    expect(
      find.descendant(of: ranking, matching: find.text('排行书籍 2')),
      findsNothing,
    );
    expect(
      find.descendant(of: ranking, matching: find.text('未读时长书籍')),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('reading-rank-1-b7')));
    await tester.pumpAndSettle();
    expect(opened, ['b7']);
    expect(tester.takeException(), isNull);
  });
}
