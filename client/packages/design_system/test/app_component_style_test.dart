import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Material uses one neutral surface ladder and a tonal selection', () {
    final theme = AppTheme.build(
      ThemePreset.warmPaper,
      AccentPreset.terracotta,
      appStyle: AppStyle.material,
    );
    final tokens = theme.extension<AppTokens>()!;
    final finish = AppComponentStyle.forStyle(AppStyle.material);
    final roles = theme.colorScheme;
    expect(tokens.canvasBg, roles.surface);
    expect(tokens.cardSurface, roles.surfaceContainerLow);
    expect(tokens.cardSurfaceSubtle, roles.surfaceContainerHigh);
    expect(tokens.accent, roles.primary);
    expect(finish.selectionFill(tokens), roles.secondaryContainer);
    expect(finish.selectionInk(tokens), roles.onSecondaryContainer);
    expect(roles.primary.g, greaterThan(roles.primary.r));
    expect(roles.primary.g, greaterThan(roles.primary.b));
    expect(
      roles.surface.computeLuminance(),
      greaterThan(tokens.cardSurface.computeLuminance()),
    );
    expect(
      tokens.cardSurface.computeLuminance(),
      greaterThan(tokens.cardSurfaceSubtle.computeLuminance()),
    );
  });

  testWidgets(
    'styles only rule editorial and white lists, never hide structural dividers',
    (tester) async {
      const decorative = ValueKey('list-rule');
      const structural = ValueKey('page-rule');
      Finder painted(Key key) => find.descendant(
        of: find.byKey(key),
        matching: find.byType(ColoredBox),
      );
      for (final style in AppStyle.values) {
        final theme = AppTheme.build(
          ThemePreset.paperLight,
          AccentPreset.slateTeal,
          appStyle: style,
        );
        final finish = AppComponentStyle.forStyle(style);
        final tokens = theme.extension<AppTokens>()!;
        expect(finish.pageGutter, greaterThanOrEqualTo(16));
        expect(finish.rowGutter, greaterThanOrEqualTo(10));
        for (final role in [
          AppSurfaceRole.input,
          AppSurfaceRole.row,
          AppSurfaceRole.pill,
        ]) {
          final decoration = finish.decoration(tokens, role, selected: true);
          expect(decoration.border, isNull);
          expect(decoration.boxShadow, isNull);
          expect(decoration.gradient, isNull);
        }
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(
              body: Column(
                children: [
                  HairlineDivider(key: decorative),
                  HairlineDivider(key: structural, structural: true),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(painted(structural), findsOneWidget);
        if (style == AppStyle.editorial || style == AppStyle.daylight) {
          expect(painted(decorative), findsOneWidget);
          expect(
            tester.getSize(painted(decorative)).width,
            tester.getSize(painted(structural)).width - 2 * finish.rowGutter,
          );
        } else {
          expect(painted(decorative), findsNothing, reason: style.name);
        }
      }
    },
  );

  test('all eight styles have distinct component structure', () {
    final rowMetrics = <(double, double, double)>{};
    final markers = <IconData>{};
    for (final style in AppStyle.values) {
      final theme = AppTheme.build(
        ThemePreset.paperLight,
        AccentPreset.slateTeal,
        appStyle: style,
      );
      final tokens = theme.extension<AppTokens>()!;
      final finish = AppComponentStyle.forStyle(tokens.appStyle);
      expect(
        rowMetrics.add((finish.rowHeight, finish.rowGutter, finish.optionGap)),
        isTrue,
        reason: style.name,
      );
      expect(markers.add(finish.optionMarker), isTrue, reason: style.name);
      expect(theme.listTileTheme.minTileHeight, finish.rowHeight);
      expect(theme.popupMenuTheme.shape, isNotNull);
      expect(
        theme.dialogTheme.titleTextStyle?.fontFamily,
        finish.serif ? 'serif' : null,
      );
    }
    expect(rowMetrics, hasLength(8));
  });

  for (final style in AppStyle.values) {
    testWidgets(
      '${style.name}: dialog, selector, card, list and tab render and work',
      (tester) async {
        tester.view.physicalSize = const Size(320, 680);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final anchor = GlobalKey();
        final theme = AppTheme.build(
          ThemePreset.paperLight,
          AccentPreset.slateTeal,
          appStyle: style,
        );
        final profile = AppComponentStyle.forStyle(style);
        var choice = 1;
        var tab = false;
        var cardTaps = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return Column(
                    children: [
                      FloatingCard(
                        onTap: () => cardTaps++,
                        child: const Text('Book cover'),
                      ),
                      const BookSearchResultCard(
                        title: 'Cloud Atlas',
                        author: 'Author',
                        sourceName: 'Library',
                      ),
                      const MinimalSettingRow(
                        title: 'Settings row',
                        icon: Icons.settings,
                      ),
                      FloatingCard(
                        key: anchor,
                        role: AppSurfaceRole.input,
                        onTap: () async {
                          choice =
                              await showFloatingMenu<int>(
                                context: context,
                                anchorKey: anchor,
                                items: const [
                                  FloatingMenuItem(
                                    value: 1,
                                    label: 'Current source',
                                    selected: true,
                                  ),
                                  FloatingMenuItem(
                                    value: 2,
                                    label: 'Other source',
                                  ),
                                ],
                              ) ??
                              choice;
                        },
                        child: const Text('Select source'),
                      ),
                      MinimalFlatTab(
                        label: 'Selected tab',
                        selected: true,
                        showIndicator: true,
                        onTap: () => tab = true,
                      ),
                      TextButton(
                        onPressed: () => showAppDialog<void>(
                          context: context,
                          builder: (dialog) => AlertDialog(
                            title: const Text('Download'),
                            content: const LinearProgressIndicator(value: .45),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(dialog).pop(),
                                child: const Text('Cancel'),
                              ),
                            ],
                          ),
                        ),
                        child: const Text('Open download'),
                      ),
                      TextButton(
                        onPressed: () => showFloatingSheet<void>(
                          context: context,
                          title: 'Select folder',
                          builder: (_) => const FloatingInput(label: 'Folder'),
                        ),
                        child: const Text('Open folder'),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        await tester.tap(find.text('Book cover'));
        await tester.tap(find.text('Selected tab'));
        expect(cardTaps, 1);
        expect(tab, isTrue);
        await tester.tap(find.text('Select source'));
        await tester.pumpAndSettle();
        expect(find.byType(AppChoiceRow), findsNWidgets(2));
        expect(
          find.descendant(
            of: find.byType(AppChoiceRow),
            matching: find.byIcon(profile.optionMarker),
          ),
          findsOneWidget,
        );
        expect(
          tester.getSize(find.byType(AppChoiceRow).first).height,
          greaterThanOrEqualTo(profile.rowHeight),
        );
        await tester.tap(find.text('Other source'));
        await tester.pumpAndSettle();
        expect(choice, 2);
        await tester.tap(find.text('Open download'));
        await tester.pumpAndSettle();
        expect(find.text('Download'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open folder'));
        await tester.pumpAndSettle();
        expect(find.text('Select folder'), findsOneWidget);
        expect(find.text('Folder'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
