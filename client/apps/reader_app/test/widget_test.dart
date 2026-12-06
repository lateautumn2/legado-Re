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
    'App boots onto Bookshelf, switches all 4 tabs, updates theme, and opens media routes',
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

      // 1. Boots onto Bookshelf tab with Floating Card books.
      expect(find.byType(BookshelfScreen), findsOneWidget);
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

      // 4. Return to Bookshelf and open text/epub, manga, and video routes.
      await tester.tap(find.text('书架'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('三体全集'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);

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
