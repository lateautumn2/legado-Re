import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/reader_engine.dart';

void main() {
  test('auto turn mode round trips and legacy settings stay timed', () {
    final original = ReaderSettings.fromJson({'autoTurnSeconds': 8});
    expect(original.autoTurnMode, ReaderAutoTurnMode.timed);
    expect(ReaderSettings.fromJson({'autoTurnSeconds': 0}).autoTurnSeconds, 5);
    final sweep = original.copyWith(autoTurnMode: ReaderAutoTurnMode.sweep);
    expect(sweep, isNot(original));
    expect(ReaderSettings.fromJson(sweep.toJson()), sweep);
  });

  const book = Book(
    id: 'auto-sweep',
    title: 'Sweep test',
    author: 'Test',
    mediaType: BookMediaType.text,
    totalChapters: 1,
    isLocal: false,
  );
  const chapter = BookChapter(
    id: 'c',
    bookId: 'auto-sweep',
    index: 0,
    title: 'Long chapter',
    url: 'https://book.example/c',
  );

  testWidgets('interval setting is independent from the dock start and stop', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var settings = const ReaderSettings(autoTurnSeconds: 5);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
        home: StatefulBuilder(
          builder: (context, setHostState) => ReaderScreen(
            book: book,
            chapters: const [chapter],
            readerSettings: settings,
            themePreset: ThemePreset.paperLight,
            accentPreset: AccentPreset.slateTeal,
            onUpdateReaderSettings: (next) =>
                setHostState(() => settings = next),
            onSelectThemePreset: (_) {},
            loadChapterContent: (_, {forceRefresh = false}) async =>
                List.filled(100, 'Paragraph of a long chapter.').join('\n'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    int page() => tester
        .widget<MinimalReaderCanvas>(find.byType(MinimalReaderCanvas))
        .currentPageIndex;
    Future<void> toggleMenu() async {
      await tester.tapAt(const Offset(195, 420));
      await tester.pumpAndSettle();
    }

    Future<void> openSettings() async {
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
    }

    Future<void> chooseInterval(int seconds, int previous) async {
      final slider = find.byKey(const ValueKey('reader-auto-turn-interval'));
      await tester.ensureVisible(slider);
      expect(find.text('$previous秒'), findsOneWidget);
      expect(tester.widget<Slider>(slider).value, previous.toDouble());
      final bounds = tester.getRect(slider);
      final gesture = await tester.startGesture(bounds.center);
      await gesture.moveTo(Offset(
        seconds == 1 ? bounds.left + 1 : bounds.right - 1,
        bounds.center.dy,
      ));
      await tester.pump();
      expect(find.text('$seconds秒'), findsOneWidget);
      expect(settings.autoTurnSeconds, previous);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(settings.autoTurnSeconds, seconds);
      Navigator.of(tester.element(slider)).pop();
      await tester.pumpAndSettle();
    }

    await toggleMenu();
    await openSettings();
    await chooseInterval(1, 5);
    expect(find.byTooltip('自动阅读'), findsOneWidget);
    await toggleMenu();
    await tester.pump(const Duration(seconds: 10));
    expect(page(), 0);

    await toggleMenu();
    await tester.tap(find.byTooltip('自动阅读'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('暂停自动阅读（每 1 秒）'), findsOneWidget);
    // Let the dock's confirmation toast clear before tapping the bottom menu.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await openSettings();
    await chooseInterval(30, 1);
    expect(find.byTooltip('暂停自动阅读（每 30 秒）'), findsOneWidget);
    await toggleMenu();
    await tester.pump(const Duration(seconds: 25));
    expect(page(), 0);
    await tester.pump(const Duration(seconds: 5));
    expect(page(), 1);

    await toggleMenu();
    await tester.tap(find.byTooltip('暂停自动阅读（每 30 秒）'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('自动阅读'), findsOneWidget);
    expect(settings.autoTurnSeconds, 30);
    await toggleMenu();
    await tester.pump(const Duration(seconds: 31));
    expect(page(), 1);
  });

  testWidgets('dock starts a progressing sweep which pauses under the menu', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var settings = const ReaderSettings(autoTurnSeconds: 1);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
        home: StatefulBuilder(
          builder: (context, setHostState) => ReaderScreen(
            book: book,
            chapters: const [chapter],
            readerSettings: settings,
            themePreset: ThemePreset.paperLight,
            accentPreset: AccentPreset.slateTeal,
            onUpdateReaderSettings: (next) =>
                setHostState(() => settings = next),
            onSelectThemePreset: (_) {},
            loadChapterContent: (_, {forceRefresh = false}) async =>
                List.generate(
                  70,
                  (i) => 'Paragraph ${i + 1} of a long chapter.',
                ).join('\n'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    MinimalReaderCanvas canvas() =>
        tester.widget(find.byType(MinimalReaderCanvas));
    Future<void> tickFrames(int frames) async {
      for (var n = 0; n < frames; n++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.tapAt(const Offset(195, 420));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    final sweepChoice = find.text('进度线翻页');
    await tester.ensureVisible(sweepChoice);
    await tester.tap(sweepChoice);
    await tester.pumpAndSettle();
    expect(settings.autoTurnMode, ReaderAutoTurnMode.sweep);
    Navigator.of(tester.element(sweepChoice)).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('自动阅读'));
    await tickFrames(3);
    expect(canvas().autoTurnSweepProgress!.value, 0);
    await tester.tapAt(const Offset(195, 420));
    await tickFrames(5);
    final line = find.byKey(const ValueKey('reader-auto-turn-sweep-line'));
    expect(line, findsOneWidget);
    final initialLineY = tester.getTopLeft(line).dy;
    await tickFrames(1);
    expect(tester.getTopLeft(line).dy, greaterThan(initialLineY));
    expect(canvas().autoTurnSweepProgress!.value, greaterThan(0.2));
    expect(canvas().autoTurnSweepProgress!.value, lessThan(0.9));
    expect(canvas().currentPageIndex, 0);
    await tester.tapAt(const Offset(195, 420));
    await tickFrames(2);
    final paused = canvas().autoTurnSweepProgress!.value;
    await tickFrames(10);
    expect(canvas().autoTurnSweepProgress!.value, paused);
    expect(canvas().currentPageIndex, 0);
    await tester.tapAt(const Offset(195, 420));
    await tickFrames(8);
    expect(canvas().currentPageIndex, 1);
    expect(canvas().autoTurnSweepCommitRevision, canvas().pageRevision);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
