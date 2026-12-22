import 'dart:async';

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

  testWidgets('MinimalBookCover and PaperThemeSwatch render cleanly',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
        home: Scaffold(
          body: Column(
            children: <Widget>[
              const MinimalBookCover(
                title: '三体全集',
                author: '刘慈欣',
                mediaLabel: 'EPUB',
                width: 90,
                height: 124,
              ),
              PaperThemeSwatch(
                preset: ThemePreset.warmPaper,
                accentPreset: AccentPreset.slateTeal,
                label: '护眼暖纸',
                selected: true,
                onTap: () => tapped = true,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('三体全集'), findsOneWidget);
    expect(find.text('EPUB'), findsOneWidget);
    await tester.tap(find.text('护眼暖纸'));
    expect(tapped, isTrue);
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

    expect(light.scaffoldBackgroundColor, const Color(0xFFF7F7F7));
    expect(warm.scaffoldBackgroundColor, const Color(0xFFEFE8DC));
    expect(dark.scaffoldBackgroundColor, const Color(0xFF000000));
    expect(sysDark.scaffoldBackgroundColor, const Color(0xFF000000));

    final lightTokens = light.extension<AppTokens>()!;
    final warmTokens = warm.extension<AppTokens>()!;
    final darkTokens = dark.extension<AppTokens>()!;

    expect(lightTokens.highlightPalette.swatches, hasLength(4));
    expect(lightTokens.highlightPalette.byIndex(0).fill, const Color(0x3DD9A538));
    expect(lightTokens.highlightPalette.byIndex(3).underline, const Color(0xFF4E5FA8));
    expect(warmTokens.highlightPalette.byIndex(1).swatch, const Color(0xFF378673));
    expect(darkTokens.highlightPalette.byIndex(2).fill, const Color(0x3BD98A6C));

    expect(lightTokens.pageCurl.pageBgOpaque.a, 1.0);
    expect(lightTokens.pageCurl.backBase.a, 1.0);
    expect(lightTokens.pageCurl.backFold.a, 1.0);
    expect(warmTokens.pageCurl.backBase, const Color(0xFFE5DBC9));
    expect(darkTokens.pageCurl.backFold, const Color(0xFF202020));
  });

  testWidgets(
      'AdaptiveShell supports detached search orb tap & longPress on mobile and rail',
      (tester) async {
    var searchTapped = 0;
    var aiLongPressed = 0;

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
          onSearchTap: () => searchTapped++,
          onSearchLongPress: () => aiLongPressed++,
          body: const Center(child: Text('Body')),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.search_rounded));
    expect(searchTapped, 1);

    await tester.longPress(find.byIcon(Icons.search_rounded));
    expect(aiLongPressed, 1);

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search_rounded));
    expect(searchTapped, 2);
  });

  testWidgets('showFloatingMenu opens compact anchored popover and returns choice',
      (tester) async {
    tester.view.physicalSize = const Size(420, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final anchorKey = GlobalKey();
    String? chosen;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.only(top: 40, right: 20),
              child: Builder(
                builder: (buttonContext) => IconButton(
                  key: anchorKey,
                  icon: const Icon(Icons.more_vert_rounded),
                  onPressed: () async {
                    chosen = await showFloatingMenu<String>(
                      context: buttonContext,
                      anchorKey: anchorKey,
                      items: const <FloatingMenuItem<String>>[
                        FloatingMenuItem<String>(
                          value: 'one',
                          label: '选项一',
                          icon: Icons.folder_outlined,
                          selected: true,
                        ),
                        FloatingMenuItem<String>(
                          value: 'two',
                          label: '选项二',
                          icon: Icons.tune_rounded,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('选项一'), findsOneWidget);
    expect(find.text('选项二'), findsOneWidget);

    await tester.tap(find.text('选项二'));
    await tester.pumpAndSettle();
    expect(chosen, 'two');
  });

  testWidgets(
      'showFloatingSheet supports optional title and custom contentPadding',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late BuildContext hostContext;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    unawaited(
      showFloatingSheet<void>(
        context: hostContext,
        title: '测试弹窗',
        builder: (_) => const Text('带标题内容'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('测试弹窗'), findsOneWidget);
    expect(find.text('带标题内容'), findsOneWidget);
    final host = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(host.shape, const RoundedRectangleBorder());
    expect(host.backgroundColor, Colors.transparent);
    expect(host.elevation, 0);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byIcon(Icons.close_rounded),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(HairlineDivider),
      ),
      findsOneWidget,
    );
    final titledScroll = tester.widget<SingleChildScrollView>(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    expect(titledScroll.padding, const EdgeInsets.fromLTRB(20, 16, 20, 20));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    unawaited(
      showFloatingSheet<void>(
        context: hostContext,
        title: null,
        contentPadding: const EdgeInsets.only(top: 2, bottom: 14),
        builder: (_) => const Text('无标题贴边内容'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('无标题贴边内容'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(HairlineDivider),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byIcon(Icons.close_rounded),
      ),
      findsNothing,
    );
    final customScroll = tester.widget<SingleChildScrollView>(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    expect(customScroll.padding, const EdgeInsets.only(top: 2, bottom: 14));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    unawaited(
      showFloatingSheet<void>(
        context: hostContext,
        title: '   ',
        contentPadding: EdgeInsets.zero,
        builder: (_) => const Text('空白标题内容'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('空白标题内容'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(HairlineDivider),
      ),
      findsNothing,
    );
    final zeroScroll = tester.widget<SingleChildScrollView>(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    expect(zeroScroll.padding, EdgeInsets.zero);
  });

  testWidgets('AdaptiveShell collapses dock to left and hides search orb on downward scroll', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const items = <AdaptiveNavItem>[
      AdaptiveNavItem(label: '书架', icon: Icons.book_outlined, selectedIcon: Icons.book),
      AdaptiveNavItem(label: '发现', icon: Icons.explore_outlined, selectedIcon: Icons.explore),
      AdaptiveNavItem(label: '统计', icon: Icons.bar_chart_outlined, selectedIcon: Icons.bar_chart),
      AdaptiveNavItem(label: '设置', icon: Icons.settings_outlined, selectedIcon: Icons.settings),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.pureWhite),
        home: AdaptiveShell(
          items: items,
          currentIndex: 1,
          onSelect: (_) {},
          onSearchTap: () {},
          body: ListView.builder(
            itemCount: 40,
            itemBuilder: (_, i) => SizedBox(height: 60, child: Text('Item $i')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final expandedRect = tester.getRect(find.byKey(const ValueKey('floating-bottom-dock')));
    final expandedWidth = expandedRect.width;
    expect(find.byKey(const ValueKey('dock-collapsed-pill')), findsNothing);
    expect(tester.getSize(find.byKey(const ValueKey('dock-search-orb-slot'))).width, closeTo(54, 0.5));
    expect(find.text('书架'), findsOneWidget);
    expect(find.text('发现'), findsOneWidget);

    // Scroll down -> dock contracts LEFT, showing only active item ('发现') and hiding search orb.
    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();

    final collapsedRect = tester.getRect(find.byKey(const ValueKey('floating-bottom-dock')));
    expect(collapsedRect.width, lessThan(expandedWidth * 0.4));
    expect(collapsedRect.left, closeTo(expandedRect.left, 0.5));
    expect(collapsedRect.right, lessThan(expandedRect.right - 100));
    expect(tester.getSize(find.byKey(const ValueKey('dock-search-orb-slot'))).width, closeTo(0, 0.5));
    expect(find.byKey(const ValueKey('dock-collapsed-pill')), findsOneWidget);
    expect(find.text('发现'), findsOneWidget);
    expect(find.text('书架'), findsNothing);
    expect(find.text('设置'), findsNothing);

    // Scroll up -> dock and search orb expand back to show all items.
    await tester.drag(find.byType(ListView), const Offset(0, 120));
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byKey(const ValueKey('floating-bottom-dock'))).width, closeTo(expandedWidth, 0.5));
    expect(tester.getSize(find.byKey(const ValueKey('dock-search-orb-slot'))).width, closeTo(54, 0.5));
    expect(find.byKey(const ValueKey('dock-collapsed-pill')), findsNothing);
    expect(find.text('书架'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);

    // Collapse again and tap the collapsed pill to restore immediately.
    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dock-collapsed-pill')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('dock-collapsed-pill')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dock-collapsed-pill')), findsNothing);
    expect(tester.getSize(find.byKey(const ValueKey('dock-search-orb-slot'))).width, closeTo(54, 0.5));
    expect(find.text('书架'), findsOneWidget);
  });

  testWidgets('AdaptiveShell ignores vertical scrolling inside modal sheets on nested navigators', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const items = <AdaptiveNavItem>[
      AdaptiveNavItem(label: '书架', icon: Icons.book_outlined, selectedIcon: Icons.book),
      AdaptiveNavItem(label: '发现', icon: Icons.explore_outlined, selectedIcon: Icons.explore),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.pureWhite),
        home: AdaptiveShell(
          items: items,
          currentIndex: 1,
          onSelect: (_) {},
          onSearchTap: () {},
          // Mimics StatefulShellBranch's nested Navigator inside AdaptiveShell.body.
          body: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    showFloatingSheet<void>(
                      context: context,
                      title: '切换发现书源',
                      builder: (_) => ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 300),
                        child: ListView.builder(
                          key: const ValueKey('source-picker-list'),
                          itemCount: 30,
                          itemBuilder: (_, i) => SizedBox(
                            height: 48,
                            child: Text('书源 $i'),
                          ),
                        ),
                      ),
                    );
                  },
                  child: const Text('打开书源'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final expandedWidth = tester.getSize(find.byKey(const ValueKey('floating-bottom-dock'))).width;

    await tester.tap(find.text('打开书源'));
    await tester.pumpAndSettle();

    await tester.drag(find.byKey(const ValueKey('source-picker-list')), const Offset(0, -240));
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byKey(const ValueKey('floating-bottom-dock'))).width, closeTo(expandedWidth, 0.5));
    expect(find.byKey(const ValueKey('dock-collapsed-pill')), findsNothing);
    expect(tester.getSize(find.byKey(const ValueKey('dock-search-orb-slot'))).width, closeTo(54, 0.5));
  });

  testWidgets('ThemeRevealHost plays circular reveal overlay on theme switch and handles rapid interruption', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final themeStep = ValueNotifier<int>(0);
    addTearDown(themeStep.dispose);

    await tester.pumpWidget(
      ValueListenableBuilder<int>(
        valueListenable: themeStep,
        builder: (context, step, _) {
          final isDark = step.isOdd;
          return MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: isDark
                ? AppTheme.build(ThemePreset.inkDark, AccentPreset.pureWhite)
                : AppTheme.build(ThemePreset.paperLight, AccentPreset.pureWhite),
            builder: (context, child) => ThemeRevealHost(
              themeKey: step,
              ringColor: isDark ? Colors.white : Colors.black,
              child: child ?? const SizedBox.shrink(),
            ),
            home: Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const ValueKey('switch-theme-btn'),
                  onPressed: () => themeStep.value++,
                  child: Text('Step $step'),
                ),
              ),
            ),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('theme-reveal-overlay')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('switch-theme-btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.byKey(const ValueKey('theme-reveal-overlay')), findsOneWidget);
    expect(find.text('Step 1'), findsOneWidget);

    // Interrupt mid-animation with another switch.
    themeStep.value = 2;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byKey(const ValueKey('theme-reveal-overlay')), findsOneWidget);
    expect(find.text('Step 2'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('theme-reveal-overlay')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ThemeRevealHost skips circular reveal overlay when reduced motion is enabled', (tester) async {
    final themeStep = ValueNotifier<int>(0);
    addTearDown(themeStep.dispose);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(400, 800),
          disableAnimations: true,
        ),
        child: ValueListenableBuilder<int>(
          valueListenable: themeStep,
          builder: (context, step, _) => Directionality(
            textDirection: TextDirection.ltr,
            child: ThemeRevealHost(
              themeKey: step,
              child: ColoredBox(
                color: step.isOdd ? Colors.black : Colors.white,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    themeStep.value = 1;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.byKey(const ValueKey('theme-reveal-overlay')), findsNothing);
  });

  testWidgets('ThemeRevealHost does not animate when system and matching preset resolve identically', (tester) async {
    final preset = ValueNotifier<ThemePreset>(ThemePreset.system);
    addTearDown(preset.dispose);

    Object visualKey(ThemeData theme) {
      final tokens = theme.extension<AppTokens>();
      return (
        theme.brightness,
        theme.scaffoldBackgroundColor.toARGB32(),
        theme.colorScheme.primary.toARGB32(),
        theme.colorScheme.surface.toARGB32(),
        theme.colorScheme.onSurface.toARGB32(),
        tokens?.canvasBg.toARGB32(),
        tokens?.cardSurface.toARGB32(),
        tokens?.cardSurfaceSubtle.toARGB32(),
        tokens?.accent.toARGB32(),
        tokens?.accentSoft.toARGB32(),
        tokens?.hairlineBorder.toARGB32(),
      );
    }

    await tester.pumpWidget(
      ValueListenableBuilder<ThemePreset>(
        valueListenable: preset,
        builder: (context, currentPreset, _) => MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: AppTheme.build(
            currentPreset,
            AccentPreset.pureWhite,
            platformBrightness: Brightness.light,
          ),
          builder: (context, child) => ThemeRevealHost(
            themeKey: visualKey(Theme.of(context)),
            ringColor: Theme.of(context).colorScheme.primary,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const Scaffold(body: Center(child: Text('Same visual theme'))),
        ),
      ),
    );
    await tester.pumpAndSettle();

    preset.value = ThemePreset.paperLight;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.byKey(const ValueKey('theme-reveal-overlay')), findsNothing);
  });
}
