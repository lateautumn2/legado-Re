import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_discover/feature_discover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('无书源时展示添加和搜索引导，两项操作都可用', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    var sources = 0;
    var searches = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DiscoverScreen(
            sources: const [],
            onOpenSources: () => sources++,
            onOpenSearch: () => searches++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('发现更多好书'), findsOneWidget);
    expect(find.textContaining('exploreUrl'), findsNothing);
    for (final label in ['添加书源', '搜索书籍']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect((sources, searches), (1, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '发现页管理显示书源名与顶部图标栏（无清空与描述），并保留顶部 Tip 弹窗',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final loginUiItems = <Map<String, Object?>>[
        <String, Object?>{
          'name': '顶部按钮',
          'type': 'button',
          'action': 'topAction()',
        },
        for (var i = 1; i <= 14; i++)
          <String, Object?>{
            'name': '扩展选项$i',
            'type': 'button',
            'action': 'opt$i()',
          },
      ];

      final source = BookSource(
        url: 'https://discover-config.example',
        name: '配置测试源',
        exploreUrl: '热榜::/hot',
        loginUrl: 'https://discover-config.example/login',
        loginUi: jsonEncode(loginUiItems),
        variable: '{"token":"init"}',
      );

      final savedVariables = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(
            ThemePreset.paperLight,
            AccentPreset.slateTeal,
          ),
          home: Scaffold(
            body: DiscoverScreen(
              sources: <BookSource>[source],
              onOpenSources: () {},
              onResolveExploreKinds: (s) async =>
                  BookSource.parseExploreKinds(s.exploreUrl),
              onExplore: (_, _, _) async => const <DiscoverSearchBook>[],
              onVerifyInWebView: (_, _, _) async => false,
              onSaveSourceVariable: (_, newVar) async {
                savedVariables.add(newVar);
              },
              onExecuteLoginAction: (_, action, _) async {
                return DiscoverActionFeedback(
                  toasts: <String>['动作已触发：$action'],
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 发现页右上角不应有快捷进入书源管理的图标入口
      expect(find.byTooltip('书源管理'), findsNothing);

      await tester.tap(find.byTooltip('发现页管理'));
      await tester.pumpAndSettle();

      final sheetFinder = find.byType(BottomSheet);
      final sheetTitleFinder = find.descendant(
        of: sheetFinder,
        matching: find.text('配置测试源'),
      );
      final verifyFinder = find.byTooltip('网页 / 人机验证');
      final saveFinder = find.byTooltip('保存并刷新');
      final closeFinder = find.byTooltip('关闭');
      final firstItemFinder = find.text('顶部按钮');

      expect(sheetTitleFinder, findsOneWidget);
      expect(find.text('发现页管理'), findsNothing);
      expect(find.textContaining('变量配置'), findsNothing);
      expect(find.text('清空变量'), findsNothing);
      expect(verifyFinder, findsOneWidget);
      expect(saveFinder, findsOneWidget);
      expect(closeFinder, findsOneWidget);
      expect(firstItemFinder, findsOneWidget);

      // 标题与验证/保存/关闭图标在同一顶部行，且位于内容列表上方
      final closeCenterY = tester.getCenter(closeFinder).dy;
      expect(tester.getCenter(verifyFinder).dy, closeTo(closeCenterY, 2));
      expect(tester.getCenter(saveFinder).dy, closeTo(closeCenterY, 2));
      expect(tester.getCenter(sheetTitleFinder).dy, closeTo(closeCenterY, 4));

      final firstItemTop = tester.getTopLeft(firstItemFinder).dy;
      expect(tester.getBottomLeft(verifyFinder).dy, lessThan(firstItemTop));
      expect(tester.getBottomLeft(saveFinder).dy, lessThan(firstItemTop));

      // 执行动作按钮 -> 顶部 Tip 弹窗展示反馈
      await tester.tap(firstItemFinder);
      await tester.pumpAndSettle();

      final tipPopupFinder = find.byKey(const Key('discover-tip-popup'));
      expect(tipPopupFinder, findsOneWidget);
      expect(find.text('动作已触发：topAction()'), findsOneWidget);
      expect(
        tester.getBottomLeft(tipPopupFinder).dy,
        lessThan(tester.getTopLeft(verifyFinder).dy),
      );

      // 手动关闭 Tip 弹窗
      await tester.tap(find.byTooltip('关闭提示'));
      await tester.pumpAndSettle();
      expect(tipPopupFinder, findsNothing);

      // 点击保存并刷新图标 -> 关闭弹窗并弹出保存提示
      await tester.tap(saveFinder);
      await tester.pumpAndSettle();
      expect(savedVariables.last, '{"token":"init"}');
      expect(find.byKey(const Key('discover-tip-popup')), findsOneWidget);
      expect(find.text('已保存配置并刷新'), findsOneWidget);
    },
  );
}
