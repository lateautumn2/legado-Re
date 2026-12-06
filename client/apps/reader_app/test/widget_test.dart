import 'package:design_system/design_system.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart';
import 'package:feature_manga/feature_manga.dart';
import 'package:feature_reader/feature_reader.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:feature_video/feature_video.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/legado_app.dart';

void main() {
  testWidgets(
    'App boots onto Bookshelf, switches all 4 tabs, updates theme, and supports real reader TOC/bookmarks/typography',
    (tester) async {
      tester.view.physicalSize = const Size(420, 880);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: LegadoApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Boots onto Bookshelf tab with Floating Card books & import pill.
      expect(find.byType(BookshelfScreen), findsOneWidget);
      expect(find.text('导入'), findsOneWidget);
      expect(find.text('三体全集'), findsOneWidget);

      // 2. Navigate across all 4 tabs via FloatingBottomDock.
      await tester.tap(find.text('发现'));
      await tester.pumpAndSettle();
      expect(find.text('书源管理'), findsOneWidget);

      await tester.tap(find.text('AI'));
      await tester.pumpAndSettle();
      expect(find.text('AI 助手'), findsOneWidget);

      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);

      // 3. Switch theme preset to inkDark and verify live AppTokens update.
      await tester.tap(find.text('暗夜深色'));
      await tester.pumpAndSettle();

      final settingsContext = tester.element(find.byType(SettingsScreen));
      expect(settingsContext.tokens.canvasBg, const Color(0xFF0D0E10));

      // 4. Return to Bookshelf and open 三体全集 in real paginated ReaderScreen.
      await tester.tap(find.text('书架'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('三体全集'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.text('第 1 章 科学边界'), findsAtLeastNWidgets(1));

      // 5. Tap center to reveal floating bars, add a bookmark, and open TOC sheet.
      await tester.tapAt(const Offset(210, 440));
      await tester.pumpAndSettle();
      expect(find.text('目录'), findsOneWidget);
      expect(find.text('排版'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.bookmark_border_rounded));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.bookmark_rounded), findsAtLeastNWidgets(1));

      await tester.tap(find.text('目录'));
      await tester.pumpAndSettle();
      expect(find.text('第 2 章 台球桌与射手'), findsOneWidget);

      // Verify bookmark is visible under the 书签 tab, then jump via TOC to chapter 2.
      await tester.tap(find.text('书签 (1)'));
      await tester.pumpAndSettle();
      expect(find.text('第 1 章 科学边界'), findsAtLeastNWidgets(1));

      await tester.tap(find.text('目录 (3)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('第 2 章 台球桌与射手'));
      await tester.pumpAndSettle();
      expect(find.text('第 2 章 台球桌与射手'), findsAtLeastNWidgets(1));

      // Open Typography sheet and change horizontal padding / page turn mode.
      await tester.tap(find.text('排版'));
      await tester.pumpAndSettle();
      expect(find.text('页边距'), findsOneWidget);
      await tester.tap(find.text('滚动'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Return to Bookshelf and verify manga & pure video routes.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BookshelfScreen), findsOneWidget);

      await tester.tap(find.text('镖人'));
      await tester.pumpAndSettle();
      expect(find.byType(MangaReaderScreen), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('中国通史纪录精选'),
        200,
        scrollable: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable && widget.axisDirection == AxisDirection.down,
        ),
      );
      await tester.tap(find.text('中国通史纪录精选'));
      await tester.pumpAndSettle();
      expect(find.byType(VideoPlayerScreen), findsOneWidget);
    },
  );
}
