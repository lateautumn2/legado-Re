import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_storage/core_storage.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/legado_app.dart';
import 'package:reader_app/app/providers.dart';
import 'package:reader_engine/reader_engine.dart';

void main() {
  testWidgets(
    'application style follows into the reader and preserves paper override',
    (tester) async {
      tester.view.physicalSize = const Size(400, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final database = LegadoDatabase.openInMemory();
      addTearDown(database.dispose);
      final settingsRepository = SqliteSettingsRepository(database);
      const existing = AppSettings(themePreset: ThemePreset.warmPaper);
      await settingsRepository.save(existing);
      const book = Book(
        id: 'theme-test-book',
        title: '主题验证',
        author: '',
        mediaType: BookMediaType.text,
        isLocal: true,
        totalChapters: 1,
      );
      final bookRepository = SqliteBookRepository(database);
      final chapterRepository = SqliteChapterRepository(database);
      await bookRepository.upsertBook(book);
      await chapterRepository.replaceChapters(book.id, [
        BookChapter(
          id: 'theme-test-chapter',
          bookId: 'theme-test-book',
          index: 0,
          title: '第一章',
          url: 'local://theme-test-book/0',
          content: List<String>.generate(
            32,
            (i) =>
                '阅读页纸色可跟随应用外观。第 ${i + 1} 段：${List.filled(12, '细雨穿过竹林。').join()}',
          ).join('\n\n'),
        ),
      ]);

      Future<void> boot(AppSettings settings) async {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              databaseProvider.overrideWithValue(database),
              bookRepositoryProvider.overrideWithValue(bookRepository),
              chapterRepositoryProvider.overrideWithValue(chapterRepository),
              initialBooksProvider.overrideWithValue([book]),
              initialSettingsProvider.overrideWithValue(settings),
              settingsRepositoryProvider.overrideWithValue(settingsRepository),
            ],
            child: const LegadoApp(),
          ),
        );
        await tester.pumpAndSettle();
      }

      final myScreen = find.byType(MyScreen);
      final themeScreen = find.byType(ThemeConfigScreen);
      Future<void> openTheme() async {
        final nav = find.text('设置');
        await tester.tap(nav);
        await tester.pumpAndSettle();
        final entry = find.text('主题设置');
        await tester.ensureVisible(entry);
        await tester.tap(entry);
        await tester.pumpAndSettle();
      }

      await boot(await settingsRepository.load());
      await openTheme();
      final initialBackground = Theme.of(
        tester.element(themeScreen),
      ).scaffoldBackgroundColor;
      final glass = find.text('液态玻璃');
      await tester.ensureVisible(glass);
      await tester.tap(glass);
      await tester.pumpAndSettle();

      final selected = await settingsRepository.load();
      expect(selected.appStyle, AppStyle.liquidGlass);
      expect(selected.themePreset, ThemePreset.warmPaper);
      final active = Theme.of(tester.element(themeScreen));
      expect(active.brightness, Brightness.light);
      expect(active.scaffoldBackgroundColor, initialBackground);
      expect(tester.element(themeScreen).tokens.appStyle, AppStyle.liquidGlass);
      expect(tester.element(themeScreen).tokens.radiusCard, 22);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(myScreen, findsOneWidget);
      expect(
        Theme.of(tester.element(myScreen)).scaffoldBackgroundColor,
        active.scaffoldBackgroundColor,
      );

      // Reach the real reader route while the app uses the selected theme color & style.
      final router = GoRouter.of(tester.element(myScreen));
      unawaited(router.push<void>('/reader/theme-test-book'));
      await tester.pumpAndSettle();
      final reader = find.byType(ReaderScreen);
      expect(reader, findsOneWidget);
      final originalReaderState = tester.state(reader);
      ThemeData readerTheme() => Theme.of(tester.element(reader));
      expect(readerTheme().brightness, Brightness.light);
      expect(readerTheme().colorScheme.primary, active.colorScheme.primary);
      expect(
        readerTheme().scaffoldBackgroundColor,
        active.scaffoldBackgroundColor,
      );
      expect(tester.element(reader).tokens.appStyle, AppStyle.liquidGlass);
      final tokens = tester.element(reader).tokens;
      expect(tokens.pageCurl.pageBgOpaque, tokens.canvasBg);
      final lumA = tokens.inkPrimary.computeLuminance() + .05;
      final lumB = tokens.canvasBg.computeLuminance() + .05;
      final textContrast = lumA > lumB ? lumA / lumB : lumB / lumA;
      expect(textContrast, greaterThanOrEqualTo(4.5));

      final canvasFinder = find.byType(MinimalReaderCanvas);
      await tester.tapAt(const Offset(371, 420));
      await tester.pumpAndSettle();
      final unchangedCanvas = tester.widget<MinimalReaderCanvas>(canvasFinder);
      expect(unchangedCanvas.currentPageIndex, greaterThan(0));
      await tester.tapAt(const Offset(200, 420));
      await tester.pumpAndSettle();
      await tester.tap(find.text('排版'));
      await tester.pumpAndSettle();
      final follow = find.text('跟随应用风格');
      await tester.ensureVisible(follow);
      await tester.tap(follow);
      await tester.pumpAndSettle();
      expect(
        await settingsRepository.load(),
        selected.copyWith(
          reader: selected.reader.copyWith(followAppStyle: false),
        ),
      );
      expect(
        readerTheme().scaffoldBackgroundColor,
        AppTheme.build(
          ThemePreset.warmPaper,
          existing.accentPreset,
        ).scaffoldBackgroundColor,
      );
      expect(
        readerTheme().colorScheme.primary,
        active.colorScheme.primary,
      );
      expect(tester.element(reader).tokens.appStyle, AppStyle.classic);
      expect(tester.state(reader), same(originalReaderState));

      final palette = tester.element(reader).tokens;
      final followBefore =
          (await settingsRepository.load()).reader.followAppStyle;
      expect(find.text('无框'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('reader-style-realistic')),
          matching: find.text('仿真'),
        ),
        findsOneWidget,
      );
      expect(find.text('电纸书'), findsOneWidget);
      expect(find.text('古典'), findsOneWidget);
      expect(find.text('水墨屏'), findsNothing);
      for (final style in ReaderStyle.values) {
        final swatch = find.byKey(ValueKey('reader-style-${style.name}'));
        await tester.ensureVisible(swatch);
        await tester.tap(swatch);
        await tester.pumpAndSettle();
        final saved = await settingsRepository.load();
        expect(saved.reader.style, style);
        expect(saved.reader.followAppStyle, followBefore);
        expect(
          saved.reader.pageTurnMode,
          unchangedCanvas.settings.pageTurnMode,
        );
        expect(saved.themePreset, ThemePreset.warmPaper);
        final applied = tester.element(reader).tokens;
        expect(applied.canvasBg, palette.canvasBg);
        expect(applied.inkPrimary, palette.inkPrimary);
        expect(applied.accent, palette.accent);
        expect(applied.pageCurl.backFold, palette.pageCurl.backFold);
        final frame = find.descendant(
          of: canvasFinder,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter is ReaderFramePainter &&
                (style == ReaderStyle.paper ||
                    (widget.painter as ReaderFramePainter).style == style),
          ),
        );
        expect(frame, style == ReaderStyle.paper ? findsNothing : findsWidgets);
        expect(applied.pageCurl.pageBgOpaque, applied.canvasBg);
        expect(
          tester.widget<MinimalReaderCanvas>(canvasFinder).currentPageIndex,
          unchangedCanvas.currentPageIndex,
        );
        expect(
          tester.widget<MinimalReaderCanvas>(canvasFinder).pages,
          same(unchangedCanvas.pages),
        );
      }
      expect(find.text('深色版'), findsNothing);
      final paper = find.text('暗夜深色');
      await tester.ensureVisible(paper);
      await tester.tap(paper);
      await tester.pumpAndSettle();
      expect(readerTheme().brightness, Brightness.dark);
      final darkSettings = await settingsRepository.load();
      expect(darkSettings.reader.style, ReaderStyle.classical);
      expect(darkSettings.themePreset, ThemePreset.inkDark);
      expect(
        tester.widget<MinimalReaderCanvas>(canvasFinder).pages,
        same(unchangedCanvas.pages),
      );

      await tester.ensureVisible(follow);
      await tester.tap(follow);
      await tester.pumpAndSettle();
      expect(
        readerTheme().scaffoldBackgroundColor,
        AppTokens.inkDark().canvasBg,
      );
      expect(tester.element(reader).tokens.appStyle, AppStyle.liquidGlass);
      expect(tester.state(reader), same(originalReaderState));
      expect((await settingsRepository.load()).reader.style, ReaderStyle.classical);
      final framelessOption = find.byKey(const ValueKey('reader-style-paper'));
      await tester.ensureVisible(framelessOption);
      await tester.tap(framelessOption);
      await tester.pumpAndSettle();
      final following = await settingsRepository.load();
      expect(following.reader.followAppStyle, isTrue);
      expect(following.reader.style, ReaderStyle.paper);
      expect(
        readerTheme().scaffoldBackgroundColor,
        AppTokens.inkDark().canvasBg,
      );
      expect(tester.element(reader).tokens.appStyle, AppStyle.liquidGlass);
      expect(tester.state(reader), same(originalReaderState));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await boot(await settingsRepository.load());
      await openTheme();
      expect(
        Theme.of(tester.element(themeScreen)).scaffoldBackgroundColor,
        AppTokens.inkDark().canvasBg,
      );
      expect(
        Theme.of(tester.element(themeScreen)).colorScheme.primary,
        AppTokens.inkDark().accent,
      );
      expect(tester.element(themeScreen).tokens.appStyle, AppStyle.liquidGlass);
      expect(tester.takeException(), isNull);
    },
  );
}
