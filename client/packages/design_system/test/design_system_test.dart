import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const navItems = <AdaptiveNavItem>[
    AdaptiveNavItem(
      label: '书架',
      icon: Icons.collections_bookmark_outlined,
      selectedIcon: Icons.collections_bookmark,
    ),
    AdaptiveNavItem(
      label: '发现',
      icon: Icons.explore_outlined,
      selectedIcon: Icons.explore,
    ),
    AdaptiveNavItem(
      label: 'AI',
      icon: Icons.auto_awesome_outlined,
      selectedIcon: Icons.auto_awesome,
    ),
    AdaptiveNavItem(
      label: '设置',
      icon: Icons.tune_outlined,
      selectedIcon: Icons.tune,
    ),
  ];

  testWidgets('AdaptiveShell renders FloatingBottomDock on mobile viewport',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
        home: AdaptiveShell(
          items: navItems,
          currentIndex: 0,
          onSelect: (_) {},
          body: const Center(child: Text('Body')),
        ),
      ),
    );

    expect(find.byType(FloatingBottomDock), findsOneWidget);
    expect(find.byType(FloatingSideRail), findsNothing);
  });

  testWidgets(
      'AdaptiveShell renders FloatingSideRail on Windows desktop viewport',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
        home: AdaptiveShell(
          items: navItems,
          currentIndex: 1,
          onSelect: (_) {},
          body: const Center(child: Text('Desktop Body')),
        ),
      ),
    );

    expect(find.byType(FloatingSideRail), findsOneWidget);
    expect(find.byType(FloatingBottomDock), findsNothing);
  });

  testWidgets('FloatingCard applies hairline border from AppTokens',
      (tester) async {
    final theme = AppTheme.build(ThemePreset.warmPaper, AccentPreset.terracotta);
    final tokens = theme.extension<AppTokens>()!;

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Scaffold(
          body: FloatingCard(
            child: Text('卡片正文'),
          ),
        ),
      ),
    );

    final container = tester.widget<Container>(find.byType(Container).first);
    final decoration = container.decoration! as BoxDecoration;
    final border = decoration.border! as Border;

    expect(decoration.color, tokens.cardSurface);
    expect(border.top.color, tokens.hairlineBorder);
    expect(border.top.width, tokens.hairlineWidth);
  });

  test('All ThemePresets build cleanly with distinct canvas colors', () {
    final light = AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal);
    final warm = AppTheme.build(ThemePreset.warmPaper, AccentPreset.terracotta);
    final dark = AppTheme.build(ThemePreset.inkDark, AccentPreset.indigoInk);
    final sysDark = AppTheme.build(
      ThemePreset.system,
      AccentPreset.forestMoss,
      platformBrightness: Brightness.dark,
    );

    expect(light.scaffoldBackgroundColor, const Color(0xFFF6F6F3));
    expect(warm.scaffoldBackgroundColor, const Color(0xFFF3EDE2));
    expect(dark.scaffoldBackgroundColor, const Color(0xFF0D0E10));
    expect(sysDark.scaffoldBackgroundColor, const Color(0xFF0D0E10));
  });
}
