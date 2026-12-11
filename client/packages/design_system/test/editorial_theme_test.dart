import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);
}

void main() {
  test('all presets and accents keep small text legible on paper', () {
    for (final preset in ThemePreset.values) {
      for (final platform in Brightness.values) {
        for (final accent in AccentPreset.values) {
          final theme = AppTheme.build(
            preset,
            accent,
            platformBrightness: platform,
          );
          final tokens = theme.extension<AppTokens>()!;
          final colors = theme.colorScheme;
          for (final surface in [
            tokens.canvasBg,
            tokens.cardSurface,
            tokens.cardSurfaceSubtle,
          ]) {
            for (final foreground in [
              tokens.inkPrimary,
              tokens.inkSecondary,
              tokens.inkMuted,
              tokens.accent,
            ]) {
              expect(
                _contrast(surface, foreground),
                greaterThanOrEqualTo(4.5),
                reason:
                    '$preset / $platform / $accent: $foreground on $surface',
              );
            }
          }
          expect(
            _contrast(colors.primary, colors.onPrimary),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            _contrast(colors.primaryContainer, colors.onPrimaryContainer),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            _contrast(colors.error, colors.onError),
            greaterThanOrEqualTo(4.5),
          );
          expect(theme.textSelectionTheme.cursorColor, tokens.accent);
        }
      }
    }
  });

  testWidgets(
    'editorial headers and book covers stay usable on narrow screens',
    (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var actionUsed = false;
      final theme = AppTheme.build(
        ThemePreset.warmPaper,
        AccentPreset.forestMoss,
      );
      final tokens = theme.extension<AppTokens>()!;

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.4)),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    MinimalSectionHeader(
                      title: '最近阅读与收藏',
                      subtitle: '来自书架的常读书籍',
                      trailingLabel: '查看全部',
                      onTrailingTap: () => actionUsed = true,
                    ),
                    const SizedBox(height: 16),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: MinimalBookCover(
                        title: '纸上旅行',
                        author: '作者',
                        mediaLabel: 'EPUB',
                        width: 96,
                        height: 144,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      final mark = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(MinimalSectionHeader),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is DecoratedBox &&
                widget.decoration is BoxDecoration &&
                (widget.decoration as BoxDecoration).color == tokens.accent,
          ),
        ),
      );
      expect(mark.decoration, isA<BoxDecoration>());
      expect(find.text('纸上旅行'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MinimalBookCover),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.decoration is BoxDecoration &&
                (widget.decoration as BoxDecoration).gradient is LinearGradient,
          ),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('查看全部'));
      await tester.pumpAndSettle();
      expect(actionUsed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
