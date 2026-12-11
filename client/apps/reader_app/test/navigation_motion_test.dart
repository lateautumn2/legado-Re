import 'package:feature_settings/feature_settings.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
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
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();

    final entry = find.text('主题设置');
    final page = find.byType(ThemeConfigScreen);
    Future<ModalRoute<dynamic>> openTheme() async {
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      return ModalRoute.of(tester.element(page))!;
    }

    final normal = await openTheme();
    expect(normal.transitionDuration, const Duration(milliseconds: 240));
    expect(normal.reverseTransitionDuration, const Duration(milliseconds: 185));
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
}
