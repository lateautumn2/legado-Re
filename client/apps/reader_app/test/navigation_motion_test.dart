import 'package:design_system/design_system.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show MethodCall, SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/legado_app.dart';

void main() {
  testWidgets('Settings navigation respects live platform reduced motion', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(420, 880);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const ProviderScope(child: LegadoApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();

    final entry = find.text('主题设置');
    final page = find.byType(ThemeConfigScreen);
    Future<ModalRoute<dynamic>> openTheme() async {
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      return ModalRoute.of(tester.element(page))!;
    }

    final windowsBuilder =
        AppMotion.pageTransitions.builders[TargetPlatform.windows]!;
    final normal = await openTheme();
    expect(normal.transitionDuration, windowsBuilder.transitionDuration);
    expect(
      normal.reverseTransitionDuration,
      windowsBuilder.reverseTransitionDuration,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    await tester.pumpAndSettle();
    // The navigator and tab remain selected as the OS setting changes.
    expect(find.byType(MyScreen), findsOneWidget);
    final reduced = await openTheme();
    expect(reduced.transitionDuration, Duration.zero);
    expect(reduced.reverseTransitionDuration, Duration.zero);
  });

  testWidgets(
    'rapid tab taps retarget one indicator, then Android pushes and pops opaque content',
    (tester) async {
      tester.view.physicalSize = const Size(420, 880);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const ProviderScope(child: LegadoApp()));
      await tester.pumpAndSettle();
      final indicator = find.byKey(const ValueKey('nav-indicator'));
      final dock = find.byType(FloatingBottomDock);
      Finder tab(String label) =>
          find.descendant(of: dock, matching: find.text(label));
      double x(Finder widget) => tester.getCenter(widget).dx;

      final start = x(indicator);
      await tester.tap(tab('设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 48));
      expect(x(indicator), inExclusiveRange(start, x(tab('设置'))));
      final mid = x(indicator);
      await tester.tap(tab('书架'));
      await tester.pump();
      expect(x(indicator), closeTo(mid, .1));
      expect(find.byType(MyScreen), findsNothing);
      await tester.pump(const Duration(milliseconds: 32));
      expect(x(indicator), lessThan(mid));
      await tester.tap(tab('设置'));
      await tester.pumpAndSettle();
      expect(x(indicator), closeTo(x(tab('设置')), .1));

      final entry = find.text('主题设置');
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 85));
      final page = find.byType(ThemeConfigScreen);
      void expectOpaqueSlide() {
        expect(tester.getTopLeft(page).dx, inExclusiveRange(0, 420));
        final fades = tester.widgetList<FadeTransition>(
          find.ancestor(of: page, matching: find.byType(FadeTransition)),
        );
        expect(fades.map((widget) => widget.opacity.value), everyElement(1));
      }

      expectOpaqueSlide();
      await tester.pumpAndSettle();

      // Verify that our ordinary push animation hasn't disabled predictive back.
      Future<void> backGesture(String action, double progress) async {
        const channel = SystemChannels.backGesture;
        final data = channel.codec.encodeMethodCall(
          MethodCall(action, {
            'touchOffset': [progress * 420, 320.0],
            'progress': progress,
            'swipeEdge': 0,
          }),
        );
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          channel.name,
          data,
          null,
        );
        await tester.pump();
      }

      final route = ModalRoute.of(tester.element(page))!;
      await backGesture('startBackGesture', 0);
      await backGesture('updateBackGestureProgress', .35);
      expect(route.popGestureInProgress, isTrue);
      await backGesture('cancelBackGesture', 0);
      await tester.pumpAndSettle();
      expect(page, findsOneWidget);
      expect(route.popGestureInProgress, isFalse);
      expect(tester.getTopLeft(page).dx, 0);

      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 95));
      expectOpaqueSlide();
      await tester.pumpAndSettle();
      expect(page, findsNothing);
      expect(find.byType(MyScreen), findsOneWidget);
    },
  );
}
