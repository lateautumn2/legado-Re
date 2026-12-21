import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance() + .05;
  final y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

void main() {
  test('custom accent preserves readable colors and adapts to paper', () {
    expect(AppSettings.fromJson(const {}).activeAccentRgb, isNull);
    expect(
      AppSettings.fromJson(const {
        'customAccentRgb': -1,
        'useCustomAccent': true,
      }).activeAccentRgb,
      isNull,
    );
    for (final paper in ThemePreset.values) {
      for (final rgb in [0, 0xffffff, 0xffcc00, 0x673388]) {
        final tokens = AppTheme.resolveTokens(
          paper,
          AccentPreset.slateTeal,
          customAccentRgb: rgb,
        );
        expect(
          contrast(tokens.accent, tokens.canvasBg),
          greaterThanOrEqualTo(4.5),
        );
        if (paper == ThemePreset.paperLight && rgb == 0x673388) {
          expect(tokens.accent, const Color(0xff673388));
        }
      }
    }
    final style = AppStyle.values.firstWhere((s) => s != AppStyle.classic);
    AppTokens resolve(int? rgb) => AppTheme.resolveTokens(
      ThemePreset.paperLight,
      AccentPreset.slateTeal,
      appStyle: style,
      customAccentRgb: rgb,
    );
    expect(resolve(0x673388).accent, const Color(0xff673388));
    expect(resolve(0x673388).canvasBg, isNot(resolve(null).canvasBg));
  });

  testWidgets(
    'pick, validate and remember a custom theme color alongside presets',
    (tester) async {
      tester.view.physicalSize = const Size(320, 660);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var settings = const AppSettings();
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (_, update) => MaterialApp(
            theme: AppTheme.build(
              settings.themePreset,
              settings.accentPreset,
              customAccentRgb: settings.activeAccentRgb,
            ),
            home: ThemeConfigScreen(
              settings: settings,
              onUpdateSettings: (value) => update(() => settings = value),
            ),
          ),
        ),
      );
      Future<void> tap(String title) async {
        final target = find.text(title);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      expect(find.text('主题色'), findsOneWidget);
      expect(find.text('强调色'), findsNothing);
      for (final label in ['雾蓝', '浅粉', '橘黄']) {
        expect(find.text(label), findsOneWidget);
      }
      await tap('自定义主题色');
      final field = find.byType(TextField);
      String code() => tester.widget<TextField>(field).controller!.text;
      final initial = code();
      await tester.drag(
        find.byKey(const ValueKey('accent-color-field')),
        const Offset(42, 30),
      );
      await tester.pumpAndSettle();
      expect(code(), isNot(initial));
      await tester.enterText(field, '#XYZ');
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '应用颜色'))
            .onPressed,
        isNull,
      );
      await tester.enterText(field, '#673388');
      await tester.pump();
      await tap('应用颜色');
      expect(settings.activeAccentRgb, 0x673388);
      expect(AppSettings.fromJson(settings.toJson()), settings);
      expect(
        Theme.of(
          tester.element(find.byType(ThemeConfigScreen)),
        ).colorScheme.primary,
        const Color(0xff673388),
      );
      await tap('雾蓝');
      expect(settings.themePreset, ThemePreset.mistBlue);
      expect(settings.activeAccentRgb, isNull);
      await tap('自定义主题色');
      expect(code(), '#673388');
      await tester.enterText(field, '115599');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(settings.customAccentRgb, 0x673388);
      expect(settings.activeAccentRgb, isNull);
    },
  );

  test('removed and unknown style values migrate cleanly while keeping paper palette', () {
    for (final name in [
      null,
      'future',
      'frostedGlass',
      'cinema',
      'material',
      'geometric',
      'daylight',
    ]) {
      final settings = AppSettings.fromJson({
        if (name != null) 'appStyle': name,
        'themePreset': 'warmPaper',
        'accentPreset': 'forestMoss',
      });
      expect(settings.appStyle, AppStyle.classic);
      expect(settings.themePreset, ThemePreset.warmPaper);
      expect(settings.accentPreset, AccentPreset.forestMoss);
    }
    final migratedFloating = AppSettings.fromJson({'appStyle': 'floating'});
    expect(migratedFloating.appStyle, AppStyle.aurora);
  });

  test('every finish round trips with readable text and inherits theme color', () {
    expect(AppStyle.values, hasLength(4));
    final radii = <double>{};
    const old = AppSettings(themePreset: ThemePreset.warmPaper);
    final baseTokens = AppTokens.warmPaper();
    for (final style in AppStyle.values) {
      final saved = old.copyWith(appStyle: style);
      expect(AppSettings.fromJson(saved.toJson()), saved);
      final theme = AppTheme.build(
        saved.themePreset,
        saved.accentPreset,
        appStyle: style,
      );
      final tokens = theme.extension<AppTokens>()!;
      expect(tokens.appStyle, style);
      expect(tokens.canvasBg, baseTokens.canvasBg);
      expect(tokens.accent, baseTokens.accent);
      expect(radii.add(tokens.radiusCard), isTrue, reason: style.name);
      for (final bg in [
        tokens.canvasBg,
        tokens.cardSurface,
        tokens.cardSurfaceSubtle,
        ?tokens.surfaceHighlight,
      ]) {
        for (final fg in [
          tokens.inkPrimary,
          tokens.inkSecondary,
          tokens.inkMuted,
          tokens.accent,
        ]) {
          expect(
            contrast(bg, fg),
            greaterThanOrEqualTo(4.5),
            reason: '$style: $fg on $bg',
          );
        }
      }
      final finish = AppComponentStyle.forStyle(style);
      final selection = finish.selectionFill(tokens);
      for (final foreground in [
        finish.selectionInk(tokens),
        tokens.inkSecondary,
      ]) {
        expect(
          contrast(foreground, selection),
          greaterThanOrEqualTo(4.5),
          reason: '$style selected row text on $selection',
        );
      }
      final colors = theme.colorScheme;
      expect(
        contrast(colors.onPrimary, colors.primary),
        greaterThanOrEqualTo(4.5),
        reason: style.name,
      );
      expect(
        contrast(colors.onPrimaryContainer, colors.primaryContainer),
        greaterThanOrEqualTo(4.5),
        reason: style.name,
      );
    }
  });

  for (final (width, scale) in [(320.0, 1.0), (360.0, 1.65), (920.0, 1.0)]) {
    testWidgets('live theme changes at $width and $scale text scale', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 745);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var settings = const AppSettings(
        themePreset: ThemePreset.warmPaper,
        accentPreset: AccentPreset.terracotta,
      );
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => MaterialApp(
            theme: AppTheme.build(
              settings.themePreset,
              settings.accentPreset,
              appStyle: settings.appStyle,
            ),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: ThemeConfigScreen(
                settings: settings,
                onUpdateSettings: (value) => setState(() => settings = value),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Material 设计'), findsNothing);
      expect(find.text('悬浮空间'), findsNothing);
      expect(find.text('几何视窗'), findsNothing);
      expect(find.text('纸感浅色'), findsNothing);
      expect(find.text('纯净昼白'), findsOneWidget);
      if (width == 320) {
        expect(
          tester.getTopLeft(find.text('液态玻璃')).dy,
          tester.getTopLeft(find.text('Arc 柔彩')).dy,
        );
      }
      for (final style in AppStyle.values) {
        final card = find.byKey(ValueKey('app-style-${style.name}'));
        await tester.ensureVisible(card);
        await tester.tap(card);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 95));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(settings.appStyle, style);
        expect(settings.themePreset, ThemePreset.warmPaper);
        expect(settings.accentPreset, AccentPreset.terracotta);
      }
    });
  }
}
