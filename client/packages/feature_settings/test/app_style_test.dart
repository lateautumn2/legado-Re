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

  test('every finish round trips with readable text and a distinct canvas', () {
    expect(AppStyle.values, hasLength(4));
    final backgrounds = <Color>{};
    const old = AppSettings(themePreset: ThemePreset.warmPaper);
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
      expect(backgrounds.add(tokens.canvasBg), isTrue, reason: style.name);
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
