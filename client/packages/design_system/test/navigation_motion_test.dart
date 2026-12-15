import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final reducedMotion in [false, true]) {
    testWidgets('press gives reversible feedback (reduced=$reducedMotion)', (
      tester,
    ) async {
      var hits = 0;
      var enabled = true;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(reduceMotion: reducedMotion),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return AppPressInkWell(
                  onTap: enabled ? () => hits++ : null,
                  child: const SizedBox(width: 120, height: 48),
                );
              },
            ),
          ),
        ),
      );
      final press = find.byType(AppPressInkWell);
      final scale = find.byType(AnimatedScale);
      final boxBefore = tester.getRect(press);
      final gesture = await tester.startGesture(boxBefore.center);
      await tester.pump(const Duration(milliseconds: 130));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(
        tester.widget<AnimatedScale>(scale).scale,
        reducedMotion ? 1 : .965,
      );
      expect(tester.getRect(press), boxBefore);
      update(() => enabled = false);
      await tester.pump();
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedScale>(scale).scale, 1);
      expect(tester.takeException(), isNull);
      expect(hits, 0);

      update(() => enabled = true);
      await tester.pump();
      await tester.tapAt(boxBefore.center);
      await tester.pumpAndSettle();
      expect(hits, 1);
      expect(tester.widget<AnimatedScale>(scale).scale, 1);
    });

    testWidgets(
      'shared dialogs lift or show immediately (reduced=$reducedMotion)',
      (tester) async {
        Object? returned;
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(reduceMotion: reducedMotion),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    returned = await showAppDialog<String>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Shared dialog'),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.of(context).pop('closed'),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pump();
        final title = find.text('Shared dialog');
        final route = ModalRoute.of(tester.element(title))!;
        expect(
          route.transitionDuration,
          reducedMotion ? Duration.zero : AppMotion.dialog,
        );
        final scale = find.ancestor(
          of: title,
          matching: find.byType(ScaleTransition),
        );
        if (reducedMotion) {
          expect(scale, findsNothing);
        } else {
          expect(
            tester.widget<ScaleTransition>(scale).scale.value,
            closeTo(.94, .001),
          );
          await tester.pump(const Duration(milliseconds: 40));
          expect(
            tester.widget<ScaleTransition>(scale).scale.value,
            inExclusiveRange(.94, 1),
          );
        }
        await tester.pumpAndSettle();
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(title, findsNothing);
        expect(returned, 'closed');
      },
    );
    testWidgets('branch transitions preserve state (reduced=$reducedMotion)', (
      tester,
    ) async {
      var selected = 0;
      var firstHits = 0;
      late StateSetter select;

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: reducedMotion),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                select = setState;
                return AdaptiveBranchTransition(
                  currentIndex: selected,
                  branches: [
                    Column(
                      children: [
                        const TextField(),
                        TextButton(
                          onPressed: () => firstHits++,
                          child: const Text('First action'),
                        ),
                      ],
                    ),
                    const Center(child: Text('Second branch')),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'retained draft');

      select(() => selected = 1);
      await tester.pump();
      final second = find.text('Second branch');
      final slide = find.ancestor(
        of: second,
        matching: find.byType(SlideTransition),
      );
      final position = tester
          .widget<SlideTransition>(
            find.descendant(
              of: find.byType(AdaptiveBranchTransition),
              matching: slide,
            ),
          )
          .position;
      expect(position.value.dx, reducedMotion ? 0 : greaterThan(0));
      final outgoing = find.text('First action', skipOffstage: false);
      expect(outgoing, findsOneWidget, reason: 'state stays mounted');
      expect(
        find.text('First action'),
        findsNothing,
        reason: 'old page does not paint at the start',
      );

      // Sample intermediate frames, before the transition settles.
      for (final dt in [16, 48, 64]) {
        await tester.pump(Duration(milliseconds: dt));
        expect(
          find.text('First action'),
          findsNothing,
          reason: 'old page does not paint mid-transition',
        );
        expect(second, findsOneWidget);
      }
      if (!reducedMotion) {
        expect(position.value.dx, inExclusiveRange(0, .026));
      }
      expect(firstHits, 0);
      await tester.pumpAndSettle();
      expect(find.text('First action'), findsNothing);

      select(() => selected = 0);
      await tester.pumpAndSettle();
      expect(find.text('retained draft'), findsOneWidget);
      await tester.tap(find.text('First action'));
      expect(firstHits, 1);
    });

    testWidgets('wide rail tracks the new tab (reduced=$reducedMotion)', (
      tester,
    ) async {
      var selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(reduceMotion: reducedMotion),
            child: child!,
          ),
          home: StatefulBuilder(
            builder: (context, setState) => AdaptiveShell(
              currentIndex: selected,
              onSelect: (index) => setState(() => selected = index),
              items: const [
                AdaptiveNavItem(
                  label: 'A',
                  icon: Icons.book_outlined,
                  selectedIcon: Icons.book,
                ),
                AdaptiveNavItem(
                  label: 'B',
                  icon: Icons.person_outline,
                  selectedIcon: Icons.person,
                ),
              ],
              body: const SizedBox.expand(),
            ),
          ),
        ),
      );
      expect(find.byType(FloatingSideRail), findsOneWidget);
      final indicator = find.byKey(const ValueKey('nav-indicator'));
      final start = tester.getCenter(indicator).dy;
      final target =
          tester.getCenter(find.byIcon(Icons.person_outline)).dy -
          tester.getCenter(find.byIcon(Icons.book)).dy +
          start;
      await tester.tap(find.text('B'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        tester.getCenter(indicator).dy,
        reducedMotion ? closeTo(target, .1) : inExclusiveRange(start, target),
      );
      await tester.pumpAndSettle();
      expect(tester.getCenter(indicator).dy, closeTo(target, .1));
    });

    testWidgets('desktop page enters and exits (reduced=$reducedMotion)', (
      tester,
    ) async {
      final theme = AppTheme.build(
        ThemePreset.paperLight,
        AccentPreset.slateTeal,
      );
      final navigation = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigation,
          theme: theme.copyWith(
            platform: TargetPlatform.windows,
            pageTransitionsTheme: reducedMotion
                ? AppTheme.reducedMotionTransitions
                : theme.pageTransitionsTheme,
          ),
          home: const Scaffold(body: Text('Underlying page')),
        ),
      );
      final route = MaterialPageRoute<void>(
        builder: (context) => const Scaffold(body: Text('Second page')),
      );
      unawaited(navigation.currentState!.push(route));
      await tester.pump();
      expect(route.transitionDuration == Duration.zero, reducedMotion);
      expect(route.reverseTransitionDuration == Duration.zero, reducedMotion);
      if (!reducedMotion) {
        await tester.pump(const Duration(milliseconds: 75));
        expect(route.animation!.value, inExclusiveRange(0, 1));
        expect(tester.getTopLeft(find.text('Second page')).dy, greaterThan(0));
        expect(
          find.ancestor(
            of: find.text('Second page'),
            matching: find.byType(FadeTransition),
          ),
          findsNothing,
          reason: 'incoming page must not blend with underlying text',
        );
      }
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Second page')).dy, 0);
      navigation.currentState!.pop();
      await tester.pump();
      if (!reducedMotion) {
        await tester.pump(const Duration(milliseconds: 75));
        expect(route.animation!.value, inExclusiveRange(0, 1));
        expect(tester.getTopLeft(find.text('Second page')).dy, greaterThan(0));
        expect(
          find.ancestor(
            of: find.text('Second page'),
            matching: find.byType(FadeTransition),
          ),
          findsNothing,
          reason: 'incoming page must not blend with underlying text',
        );
      }
      await tester.pumpAndSettle();
      expect(find.text('Second page'), findsNothing);
    });

    testWidgets('floating sheets and menus animate (reduced=$reducedMotion)', (
      tester,
    ) async {
      final anchor = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: reducedMotion),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return Column(
                  children: [
                    TextButton(
                      key: anchor,
                      onPressed: () => unawaited(
                        showFloatingMenu<int>(
                          context: context,
                          anchorKey: anchor,
                          items: const [
                            FloatingMenuItem(value: 1, label: 'Menu item'),
                          ],
                        ),
                      ),
                      child: const Text('Open menu'),
                    ),
                    TextButton(
                      onPressed: () => unawaited(
                        showFloatingSheet<void>(
                          context: context,
                          builder: (_) => const Text('Sheet body'),
                        ),
                      ),
                      child: const Text('Open sheet'),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open menu'));
      await tester.pump();
      final menu = find.text('Menu item');
      final scaleFinder = find.ancestor(
        of: menu,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is ScaleTransition && widget.alignment != Alignment.center,
        ),
      );
      final scale = tester.widget<ScaleTransition>(scaleFinder).scale;
      expect(scale.value, reducedMotion ? 1 : closeTo(0.96, 0.0001));
      await tester.pumpAndSettle();
      expect(scale.value, 1);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      expect(menu, findsNothing);

      await tester.tap(find.text('Open sheet'));
      await tester.pump();
      final sheet = find.text('Sheet body');
      final sheetRoute = ModalRoute.of(tester.element(sheet))!;
      expect(sheetRoute.transitionDuration == Duration.zero, reducedMotion);
      expect(
        sheetRoute.reverseTransitionDuration == Duration.zero,
        reducedMotion,
      );
      await tester.pumpAndSettle();
      Navigator.of(tester.element(sheet)).pop();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    });

    testWidgets(
      'bottom dock supports liquid-glass drag scrubbing and flight stretch (reduced=$reducedMotion)',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var selected = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(
              ThemePreset.paperLight,
              AccentPreset.slateTeal,
              appStyle: AppStyle.liquidGlass,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(reduceMotion: reducedMotion),
              child: child!,
            ),
            home: StatefulBuilder(
              builder: (context, setState) => AdaptiveShell(
                currentIndex: selected,
                onSelect: (index) => setState(() => selected = index),
                items: const [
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
                    label: '记录',
                    icon: Icons.bar_chart_outlined,
                    selectedIcon: Icons.bar_chart,
                  ),
                  AdaptiveNavItem(
                    label: '设置',
                    icon: Icons.settings_outlined,
                    selectedIcon: Icons.settings_rounded,
                  ),
                ],
                body: const SizedBox.expand(),
              ),
            ),
          ),
        );

        final dock = find.byType(FloatingBottomDock);
        final indicator = find.byKey(const ValueKey('nav-indicator'));
        final startX = tester.getCenter(indicator).dx;
        final restSize = tester.getSize(indicator);
        final restWidth = restSize.width;
        final tab0Rect = tester.getRect(find.text('书架'));
        final icon0Rect = tester.getRect(find.byIcon(Icons.collections_bookmark));
        final indicatorRect = tester.getRect(indicator);
        // Single active layer wraps both icon and text together.
        expect(indicatorRect.top, lessThanOrEqualTo(icon0Rect.top));
        expect(indicatorRect.bottom, greaterThanOrEqualTo(tab0Rect.bottom));
        expect(restWidth, greaterThan(54));

        // Drag across the bottom dock from tab 0 toward tab 2.
        final tab0Center = tester.getCenter(find.text('书架'));
        final tab2Center = tester.getCenter(find.text('记录'));
        final drag = await tester.startGesture(tab0Center);
        await drag.moveBy(const Offset(36, 0));
        await tester.pump();
        await drag.moveTo(tab2Center);
        await tester.pump();

        expect(selected, 2);
        expect(tester.getCenter(indicator).dx, closeTo(tab2Center.dx, 6));
        expect(
          tester.getSize(indicator).width,
          reducedMotion ? closeTo(restWidth, .1) : greaterThan(restWidth),
        );

        await drag.up();
        await tester.pumpAndSettle();
        expect(selected, 2);
        expect(tester.getCenter(indicator).dx, closeTo(tab2Center.dx, 1));
        expect(tester.getSize(indicator).width, closeTo(restWidth, .1));

        // Tap back to tab 0: indicator stretches mid-flight unless reduced.
        await tester.tap(find.descendant(of: dock, matching: find.text('书架')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        if (!reducedMotion) {
          expect(tester.getSize(indicator).width, greaterThan(restWidth));
        } else {
          expect(tester.getSize(indicator).width, closeTo(restWidth, .1));
        }
        await tester.pumpAndSettle();
        expect(selected, 0);
        expect(tester.getCenter(indicator).dx, closeTo(startX, 1));
        expect(tester.getSize(indicator).width, closeTo(restWidth, .1));
      },
    );

    testWidgets(
      'CapsuleTabBar slides and supports drag scrubbing (reduced=$reducedMotion)',
      (tester) async {
        var selected = 0;
        const alignKey = ValueKey('capsule-align');
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(
              ThemePreset.paperLight,
              AccentPreset.slateTeal,
              appStyle: AppStyle.editorial,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(reduceMotion: reducedMotion),
              child: child!,
            ),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => CapsuleTabBar(
                  indicatorAlignKey: alignKey,
                  selectedIndex: selected,
                  onSelect: (index) => setState(() => selected = index),
                  items: const [
                    CapsuleTabItem(label: '目录', count: '12'),
                    CapsuleTabItem(label: '书签', count: '2'),
                    CapsuleTabItem(label: '笔记', count: '1'),
                  ],
                ),
              ),
            ),
          ),
        );

        final alignFinder = find.byKey(alignKey);
        expect(
          tester.widget<AnimatedAlign>(alignFinder).alignment,
          Alignment.bottomLeft,
        );
        await tester.tap(find.text('书签'));
        await tester.pumpAndSettle();
        expect(selected, 1);
        expect(
          tester.widget<AnimatedAlign>(alignFinder).alignment,
          Alignment.bottomCenter,
        );

        final drag = await tester.startGesture(tester.getCenter(find.text('书签')));
        await drag.moveBy(const Offset(36, 0));
        await tester.pump();
        await drag.moveTo(tester.getCenter(find.text('笔记')));
        await tester.pump();
        await drag.up();
        await tester.pumpAndSettle();
        expect(selected, 2);
        expect(
          tester.widget<AnimatedAlign>(alignFinder).alignment,
          Alignment.bottomRight,
        );
      },
    );
  }

  testWidgets(
    'nav-indicator decoration stays continuous without post-switch flash across styles',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final style in AppStyle.values) {
        var selected = 0;
        final theme = AppTheme.build(
          ThemePreset.paperLight,
          AccentPreset.slateTeal,
          appStyle: style,
        );
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey<AppStyle>(style),
            theme: theme,
            home: StatefulBuilder(
              builder: (context, setState) => AdaptiveShell(
                currentIndex: selected,
                onSelect: (index) => setState(() => selected = index),
                items: const [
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
                ],
                body: const SizedBox.expand(),
              ),
            ),
          ),
        );

        final indicatorFinder = find.byKey(const ValueKey('nav-indicator'));
        final restDecoration =
            tester.widget<Container>(indicatorFinder).decoration! as BoxDecoration;

        await tester.tap(find.text('发现'));
        await tester.pump();

        for (final dt in const <int>[16, 48, 80, 140, 210]) {
          await tester.pump(Duration(milliseconds: dt));
          final dec =
              tester.widget<Container>(indicatorFinder).decoration! as BoxDecoration;
          if (style == AppStyle.liquidGlass) {
            final grad = dec.gradient! as LinearGradient;
            final border = dec.border! as Border;
            expect(grad.colors.first.a, greaterThanOrEqualTo(0.279));
            expect(border.top.color.a, greaterThanOrEqualTo(0.359));
            expect(dec.boxShadow!.single.blurRadius, greaterThanOrEqualTo(9.9));
          } else {
            expect(dec, equals(restDecoration));
          }
        }

        await tester.pumpAndSettle();
        final finalDecoration =
            tester.widget<Container>(indicatorFinder).decoration! as BoxDecoration;
        expect(finalDecoration, equals(restDecoration));
      }
    },
  );
}
