import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final reducedMotion in [false, true]) {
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
        matching: find.byType(ScaleTransition),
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
  }
}
